#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
using namespace std;
// A perspective rasterizer for the scene and menu artwork. No external
// textures. The starter uses a small pixel grid. The example renders at native
// Retina size.
#ifndef GRID_WIDTH
#define GRID_WIDTH 2880
#endif
constexpr int W = GRID_WIDTH, H = W * 5 / 8;
constexpr double pixelScale = W / 1440.0;
struct V {
  double x, y, z;
  V operator+(V a) const { return {x + a.x, y + a.y, z + a.z}; }
  V operator-(V a) const { return {x - a.x, y - a.y, z - a.z}; }
  V operator*(double t) const { return {x * t, y * t, z * t}; }
  V operator*(V t) const { return {x * t.x, y * t.y, z * t.z}; }
};
V rgb(int c) {
  return V{double(c >> 16), double(c >> 8 & 255), double(c & 255)};
}
double cap(double x) { return clamp(x, 0., 1.); }
V mix(V a, V b, double t) { return a + (b - a) * cap(t); }
unsigned h(int x, int y) {
  unsigned n = x * 3198571u + y * 1723951u;
  n = (n ^ (n >> 16)) * 0x45d9f3bu;
  n = (n ^ (n >> 16)) * 0x45d9f3bu;
  return n ^ (n >> 16);
}
double r(int x, int y) { return (h(x, y) % 1000) * .001; }
struct Pixel {
  V color;
  float d;
  char glow;
};
Pixel img[H][W];
V eye{0, 3.25, 0};
double yaw = .28, pitch = -.012, f = 801 * pixelScale;
V cam(V q) {
  V p = q - eye;
  double d = p.z * cos(yaw) + p.x * sin(yaw);
  return {p.x * cos(yaw) - p.z * sin(yaw), p.y * cos(pitch) + d * sin(pitch),
          d * cos(pitch) - p.y * sin(pitch)};
}
enum {
  Grass = 1,
  Dirt,
  Oak,
  Leaf,
  Stone,
  Plank,
  Roof,
  Water,
  Snow,
  Sand,
  Light,
  Dark,
  Glass,
  Gravel,
  Birch,
  Brick
};
int colors[] = {0,        0x82b83c, 0x986546, 0x765534, 0x508934, 0x90908e,
                0xd7a264, 0x6c402d, 0x397ae2, 0xf9ffff, 0xe1d39d, 0xffbc47,
                0x352432, 0xffce75, 0xc3a06b, 0xf1efe1, 0x985043};
// Coordinates live in world space. All phases keep the same surfaces and
// landmarks.
V tex(int m, int a, int b, int axis) {
  double t = .86 + .26 * r(a, b) + .09 * r(a / 2, b / 2);
  int u = a & 15, v = b & 15;
  if (m < 0)
    return rgb(-m) * t;
  if (m == Grass && axis != 1 && v < 12 - (h(a, 0) % 4))
    m = Dirt;
  if (m == Plank || m == Roof || m == Brick) {
    int j = m == Brick ? 5 : 4;
    int w = m == Brick ? 10 : 16;
    t = (b % j == 0 || (a + (b / j) * w / 2) % w == 0)
            ? .68
            : .86 + .22 * r(a / 4, b) + .08 * r(a, b);
  }
  if (m == Leaf)
    t = .69 + .43 * r(a, b) + .2 * r(a / 2, b / 2);
  if (m == Oak)
    t = axis == 1 ? .9 + .17 * sin(max(abs(u - 7), abs(v - 7)) * 2)
                  : .65 + .5 * r(a, b / 7) + .13 * r(a, b);
  if (m == Birch && r(a / 5, b) > .84)
    t *= .24;
  if (m == Stone)
    t = .74 + .35 * r(a / 4, b / 3) + .18 * r(a, b);
  if (m == Water)
    t = .93 + .07 * r(a / 6, b) + .04 * r(a, b) +
        (r(a / 5, b) > .976 ? .18 : 0);
  return rgb(colors[m]) * t;
}
// Project a textured quad using perspective-correct coordinates and a depth
// buffer.
void face(V p, V U, V B, int m, int ax, double shade) {
  V P = cam(p), A = cam(p + U) - P, C = cam(p + B) - P;
  double l = W, rt = 0, up = H, down = 0;
  for (auto q : {P, P + A, P + C, P + A + C}) {
    if (q.z < .15)
      return;
    double x = W * .5 + f * q.x / q.z, y = H * .5 - f * q.y / q.z;
    l = min(l, x);
    rt = max(rt, x);
    up = min(up, y);
    down = max(down, y);
  }
  int a0 = (ax == 0 ? p.z : p.x) * 16 + 4096,
      b0 = (ax == 1 ? p.z : p.y) * 16 + 4096;
  double ua = 16 * (U.x + U.z), vb = 16 * (B.y + B.z);
  for (int j = max(0, int(up)); j <= min(H - 1, int(down)); j++) {
    double y = (H * .5 - j - .5) / f;
    double e = A.y - y * A.z, g = C.y - y * C.z, k = y * P.z - P.y;
    for (int i = max(0, int(l)); i <= min(W - 1, int(rt)); i++) {
      double x = (i + .5 - W * .5) / f;
      double d = A.x - x * A.z, b = C.x - x * C.z, o = x * P.z - P.x;
      double det = d * g - b * e;
      if (abs(det) < 1e-12)
        continue;
      double s = (o * g - b * k) / det, t = (d * k - o * e) / det;
      if (s < 0 || t < 0 || s > 1 || t > 1)
        continue;
      double z = P.z + s * A.z + t * C.z;
      Pixel &pix = img[j][i];
      if (pix.d && pix.d < z)
        continue;
      int a = a0 + s * ua, c = b0 + t * vb;
      if (m == Leaf && r(a + 133, c) < .11)
        continue;
      pix = {tex(m, a, c, ax) * shade, float(z),
             char(m == Light || m == Glass ? 1
                  : m == Water             ? 2
                                           : 0)};
    }
  }
}
void box(double x, double y, double z, int m, double w = 1, double ht = 1,
         double dep = 1) {
  V p{x, y, z}, X{w, 0, 0}, Y{0, ht, 0}, Z{0, 0, dep};
  if (x > eye.x)
    face(p, Z, Y, m, 0, .91);
  if (x + w < eye.x)
    face(p + X, Z, Y, m, 0, .67);
  if (y + ht < eye.y)
    face(p + Y, X, Z, m, 1, 1.06);
  if (y > eye.y)
    face(p, X, Z, m, 1, .52);
  if (z > eye.z)
    face(p, X, Y, m, 2, .805);
}
int ground(int x, int z) {
  double a = x - 4 * sin(z * .13) - .15 * z;
  double v = 1 + (abs(a) - 12) * .21 + 1.1 * sin(z * .31) + .68 * sin(x * .58);
  if (z < 20 && x >= 3 && x < 17)
    return 1;
  if (z < 8 && x < 4)
    return 1 + (x < -4);
  if (z < 10 && x < 2)
    return 1;
  if (z > 34)
    v += max(0., min(1., (z - 34) * .035)) *
         (10 + 7 * sin(.19 * x + .05 * z) + 7 * sin(.097 * x - .18 * z) +
          4 * cos(.35 * x + .1 * z) + 2 * sin(.7 * x));
  return max(-1, int(floor(v)));
}
void tree(int x, int y, int z, int m = Oak) {
  int n = 4 + h(x, z) % 3;
  for (int j = -2; j <= 1; j++) {
    int w = j >= 0 ? 1 : 2;
    for (int i = -w; i <= w; i++)
      for (int k = -w; k <= w; k++)
        if (abs(i) != w || abs(k) != w || r(i + x, z + k + j) > .5)
          box(x + i, y + n + j, z + k, Leaf);
  }
  box(x, y, z, m, 1, n, 1);
}
void lamp(double x, double y, double z) {
  box(x - .19, y, z - .19, Dark, .38, .09, .38);
  box(x - .15, y + .09, z - .15, Light, .3, .36, .3);
  box(x - .19, y + .45, z - .19, Dark, .38, .09, .38);
  for (int i : {-1, 1})
    for (int k : {-1, 1})
      box(x + i * .15 - .02, y, z + k * .15 - .02, Dark, .04, .49, .04);
  box(x - .06, y + .52, z - .06, Dark, .12, .2, .12);
}
void house(int x, int z) {
  for (int i = 0; i < 7; i++)
    for (int j = 0; j < 6; j++) {
      if (i == 0 || i == 6 || j == 0 || j == 5) {
        box(x + i, 1, z + j, Stone);
        box(x + i, 2, z + j,
            (i == 0 || i == 6) && (j == 0 || j == 5) ? Oak : Plank, 1, 3, 1);
      }
      if (j == 0 || j == 5)
        for (int q = 0; q < min(i, 6 - i); q++)
          box(x + i, 5 + q, z + j, Plank);
    }
  for (int i = -2; i <= 15; i++) {
    double xx = i * .5, yy = 8 - abs(xx - 3.25) * .91;
    box(x + xx, yy, z - 1, Roof, .5, .85, 8);
    box(x + xx, yy, z - 1.05, -0x93562d, .5, .19, .06);
  }
  for (auto i : {1, 5, 3}) {
    double y = i == 3 ? 6 : 2.6;
    box(x + i - .15, y - .13, z - .06, Dark, 1.3, 1.32, .1);
    for (int j = 0; j < 2; j++)
      for (int k = 0; k < 2; k++)
        box(x + i + j * .55, y + k * .55, z - .09, Glass, .46, .46, .05);
    box(x + i - .28, y - .2, z - .23, Roof, 1.56, .18, .3);
  }
  box(x + 2.85, 1, z - .1, Oak, 1.3, 2.62, .14);
  box(x + 3, 1, z - .19, Plank, 1, 2.34, .1);
  box(x + 3.1, 2.16, z - .2, Glass, .8, .89, .1);
  box(x + 3.84, 1.89, z - .23, Dark, .13, .14, .12);
  box(x + 5, 5, z + 2, Brick, 1, 3.3, 1);
  box(x + 4.88, 8.25, z + 1.88, Stone, 1.24, .31, 1.24);
  for (int i : {0, 6}) {
    box(x + i + .29, 1, z - 1.6, Oak, .46, 3.72, .46);
    lamp(x + i + .52, 4.65, z - 1.39);
  }
  box(x, 4.08, z - 1.85, Roof, 7, .42, 2);
}
void draw() {
  for (int z = 1; z < 100; z++)
    for (int x = -58; x < 110; x++) {
      int y = ground(x, z);
      if (y < 0)
        box(x, -1, z, Water);
      else {
        int m = y > 14 + r(x, z) * 3 ? Snow
                : y > 10             ? Stone
                : y == 0             ? Sand
                                     : Grass;
        if (z < 13 && abs(x - 9 + .47 * (12 - z)) < 1.54)
          m = Gravel;
        box(x, y - 1, z, m);
        if (y > 0)
          box(x, y - 8, z, y > 10 ? Stone : Dirt, 1, 7, 1);
        if (m == Grass && (z > 20 || x < -3 || x > 15) && r(x, z) > .939)
          tree(x, y, z, r(x, z) > .986 ? Birch : Oak);
        if (!(x == -3 && z == 6) && y == 1 && m == Grass && z < 18 &&
            (x < 5 || x > 12) && r(x, z) < .64) {
          for (int i = 0; i < 9; i++)
            box(x + r(i + x, z), 1, z + r(i + z, x), -0x83b13c, .061,
                .15 + r(i, x) * .29, .065);
          if (r(x, z) < .32) {
            box(x + .47, 1, z + .47, -0x53832d, .06, .53, .06);
            box(x + .38, 1.45, z + .38, r(x, z) < .16 ? -0xff4135 : -0xffe285,
                .25, .2, .25);
          }
        }
      }
    }
  house(6, 13);
  tree(-3, 1, 6);
  tree(14, 1, 10, Birch);
  for (int x = 3; x < 8; x++) {
    box(x, 1, 11, Oak, .23, 1.25, .23);
    for (double y : {1.41, 1.88})
      box(x, y, 11.05, Plank, 1, .17, .14);
  }
  for (int x = 3; x < 6; x++)
    for (int z = 8; z < 11; z++)
      for (int j = 0; j < 24; j++)
        box(x + r(j, z), 1, z + r(x, j), -0xe2ac38, .085, .46 + .46 * r(j, x),
            .085);
  box(-.64, 1, 5.4, Oak, .23, 3, .23);
  box(-.64, 3.87, 5.38, Plank, 1.27, .22, .27);
  lamp(.37, 3.19, 5.52);
  double x = 3.39, z = 5.6;
  box(x, 1, z, Dark, 1.61, 1.04, .96);
  for (int i = 0; i < 2; i++) {
    double y = 1.08 + i * .62, ht = i ? .26 : .52;
    box(x + .08, y, z - .004, -0xd58b33, 1.45, ht, .02);
    box(x - .008, y, z + .08, -0xae6127, .02, ht, .8);
  }
  box(x + .08, 2.04, z + .08, -0xe09e49, 1.45, .015, .8);
  box(x + .68, 1.45, z - .08, -0xc8d4cd, .23, .38, .09);
  for (int j = 0; j < 18; j++) {
    double z = 55 + r(j, 4) * 72, x = -30 + r(j, 8) * 161;
    for (int i = 0; i < 5; i++)
      box(x + i * 4, 28 + r(j, 1) * 6, z + floor(r(i, j) * 5), Snow, 5, 1.6, 6);
  }
}
void put(V a) {
  for (double c : {a.x, a.y, a.z})
    putchar(clamp(int(c), 0, 255));
}
int main(int argc, char **argv) {
  if (argc < 2)
    return 2;
  int n = atoi(argv[1]);
  if (n < 0 || n > 4)
    return 2;
  bool nearView = argc > 2;
  if (nearView) {
    eye = {1.1, 3.1, 1.8};
    yaw = .32;
    pitch = -.035;
    f = 1024 * pixelScale;
  }
  if (n == 4) {
    for (int j = 0; j < 128; j++)
      for (int i = 0; i < 128; i++) {
        int x = i - 56, z = 95 - j, y = ground(x, z);
        int c = y == -1          ? 0x3c79be
                : y == 0         ? 0xdccc94
                : y > 14         ? 0xeaf3ee
                : y > 12         ? 0x858982
                : r(x, z) > .935 ? 0x376638
                                 : 0x81b749;
        if (x >= 5 && x < 14 && z >= 12 && z < 20)
          c = 0x984a27;
        put(rgb(c) *
            (.91 + .07 * r(i, j) + .11 * clamp(y - ground(x, z + 1), -1, 1)));
      }
    return 0;
  }
  draw();
  box(23, 30, 68, Snow, 17, 2.6, 6);
  box(29, 30, 71, Snow, 16, 2.6, 8);
  box(42, 30, 65, Snow, 6, 2.6, 9);
  box(40, 30, 73, Snow, 21, 2.6, 6);

  int skies[] = {0x8499d9, 0x448af2, 0x715584, 0x0c1536},
      horizons[] = {0xffcf99, 0xc3e8ff, 0xff8c56, 0x355583};
  V mul[] = {V{1.05, .81, .69}, V{1., .988, .99}, V{.96, .56, .47},
             V{.29, .39, .61}};
  for (int j = 0; j < H; j++)
    for (int i = 0; i < W; i++) {
      Pixel p = img[j][i];
      V sky = mix(rgb(skies[n]), rgb(horizons[n]), j / (465. * pixelScale));
      int u = i / (3 * pixelScale), v = j / (3 * pixelScale);
      if (n == 3 && h(u, v) % 537 == 0)
        sky = rgb(0xafcaff);
      double dx = abs(i / pixelScale - (n == 1 ? 638 : 635)),
             dy = abs(j / pixelScale - (n == 1   ? 118
                                   : n == 3 ? 131
                                            : 194));
      double rad = hypot(dx, dy);
      sky = mix(sky, rgb(n == 3 ? 0x89b4fa : 0xfffbc7), .36 * exp(-rad * .014));
      if (max(dx, dy) < 35)
        sky = rgb(n == 3 ? 0xc8e7ff : 0xffffe4);
      V c = sky;
      if (p.d) {
        c = p.color * mul[n];
        if (p.glow == 1)
          c = mix(rgb(0xffac3e), rgb(0xfff39a), r(u, v) * .6);
        if (p.glow == 2)
          c = mix(c, sky, .17);
        c = mix(c, rgb(horizons[n]), 1 - exp(-pow(p.d / 81., 1.62)));
      }
      if (p.d && p.glow != 1) {
        double shadow = 0;
        for (int k : {2, 5, 11, 23, 39})
          for (int a : {-1, 1})
            for (int b : {-1, 1}) {
              auto z = img[clamp(j + int(round(k * pixelScale)) * b, 0, H - 1)]
                          [clamp(i + int(round(k * pixelScale)) * a, 0, W - 1)]
                              .d;
              if (z && z < p.d - .12 && p.d - z < 2.8)
                shadow += .022;
            }
        c = c * (1 - shadow);
      }
      if (n != 1 && !nearView) {
        auto bloom = [&](int x, int y, double radius, double strength) {
          double x1 = i / pixelScale - x, y1 = j / pixelScale - y;
          c = c + V{255, 136, 31} * (strength * exp(-(x1 * x1 + y1 * y1) /
                                                    (radius * radius)));
        };
        bloom(547, 426, 66, .36);
        bloom(909, 355, 38, .3);
        bloom(1016, 281, 54, .27);
        bloom(1017, 500, 85, .23);
        bloom(1101, 466, 60, .22);
        bloom(1015, 602, 125, .19);
        bloom(528, 712, 142, .17);
      }
      put(c);
    }
}
