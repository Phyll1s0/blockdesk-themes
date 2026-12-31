/* Real virtual pointer test input for an explicitly isolated wlroots compositor.
 * Protocol wire signatures follow the public wlr-virtual-pointer v1 interface:
 * https://github.com/swaywm/wlr-protocols/blob/master/unstable/wlr-virtual-pointer-unstable-v1.xml
 * This helper is CI only; the product never creates a virtual pointer.
 */
#define _DEFAULT_SOURCE
#include <wayland-client.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/stat.h>

static const struct wl_message pointer_methods[] = {
    {"motion","uff",NULL}, {"motion_absolute","uuuuu",NULL},
    {"button","uuu",NULL}, {"axis","uuf",NULL}, {"frame","",NULL},
    {"axis_source","u",NULL}, {"axis_stop","uu",NULL},
    {"axis_discrete","uufi",NULL}, {"destroy","",NULL}
};
static const struct wl_interface pointer_interface = {
    "zwlr_virtual_pointer_v1",1,9,pointer_methods,0,NULL
};
static const struct wl_interface *const create_types[] = {
    &wl_seat_interface, &pointer_interface
};
static const struct wl_message manager_methods[] = {
    {"create_virtual_pointer","?on",create_types}, {"destroy","",NULL}
};
static const struct wl_interface manager_interface = {
    "zwlr_virtual_pointer_manager_v1",1,2,manager_methods,0,NULL
};
static struct wl_proxy *manager;
static struct wl_seat *seat;

static void global(void *unused, struct wl_registry *registry, uint32_t name,
                   const char *interface, uint32_t version) {
    (void)unused;(void)version;
    if (!strcmp(interface,manager_interface.name))
        manager=wl_registry_bind(registry,name,&manager_interface,1);
    else if (!strcmp(interface,"wl_seat")&&!seat)
        seat=wl_registry_bind(registry,name,&wl_seat_interface,1);
}
static void removed(void *unused,struct wl_registry *registry,uint32_t name) {
    (void)unused;(void)registry;(void)name;
}
static const struct wl_registry_listener listener={global,removed};
static uint32_t ms(void) {
    struct timespec now;clock_gettime(CLOCK_MONOTONIC,&now);
    return (uint32_t)(now.tv_sec*1000ULL+now.tv_nsec/1000000);
}
static int roundtrip(struct wl_display *display) {
    if(wl_display_roundtrip(display)<0){fputs("Wayland protocol test failed\n",stderr);exit(1);}
    return 0;
}
int main(int argc,char **argv) {
    /* Refuse the host socket or arbitrary display even if invoked accidentally. */
    const char *dir=getenv("XDG_RUNTIME_DIR"),*name=getenv("WAYLAND_DISPLAY");
    if(argc!=3||!dir||!name||strncmp(dir,"/tmp/living-native-",19)||strchr(name,'/')||strncmp(name,"wayland-",8)||getenv("WAYLAND_SOCKET"))return 2;
    long x=strtol(argv[1],NULL,10),y=strtol(argv[2],NULL,10);
    if(x<0||x>=1280||y<0||y>=720)return 2;
    struct wl_display *display=wl_display_connect(NULL);
    if(!display)return 3;
    struct wl_registry *registry=wl_display_get_registry(display);
    wl_registry_add_listener(registry,&listener,NULL);roundtrip(display);
    if(!manager||!seat)return 4;
    struct wl_proxy *pointer=wl_proxy_marshal_flags(manager,0,&pointer_interface,1,0,seat,NULL);
    roundtrip(display);usleep(250000);
    wl_proxy_marshal_flags(pointer,1,NULL,1,0,ms(),(uint32_t)x,(uint32_t)y,1280u,720u);
    wl_proxy_marshal_flags(pointer,4,NULL,1,0);roundtrip(display);usleep(150000);
    wl_proxy_marshal_flags(pointer,2,NULL,1,0,ms(),0x110u,1u);
    wl_proxy_marshal_flags(pointer,4,NULL,1,0);roundtrip(display);usleep(100000);
    wl_proxy_marshal_flags(pointer,2,NULL,1,0,ms(),0x110u,0u);
    wl_proxy_marshal_flags(pointer,4,NULL,1,0);roundtrip(display);usleep(250000);
    wl_proxy_marshal_flags(pointer,8,NULL,1,WL_MARSHAL_FLAG_DESTROY);
    wl_proxy_marshal_flags(manager,1,NULL,1,WL_MARSHAL_FLAG_DESTROY);
    wl_seat_destroy(seat);wl_registry_destroy(registry);wl_display_disconnect(display);
    return 0;
}
