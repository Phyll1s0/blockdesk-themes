#import <ScreenSaver/ScreenSaver.h>
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

@interface SPFontaineSkyView : ScreenSaverView
@end

@implementation SPFontaineSkyView {
    NSBundle *_bundle;
    CALayer *_poster;
    AVPlayerLayer *_video;
    AVPlayerLooper *_loop;
    NSString *_scene;
    BOOL _hasNight, _hasDusk;
}

- (instancetype)initWithFrame:(NSRect)frame isPreview:(BOOL)preview {
    if (!(self = [super initWithFrame:frame isPreview:preview])) return nil;
    _bundle = [NSBundle bundleForClass:self.class];
    _hasNight = [_bundle URLForResource:@"night" withExtension:@"mp4"] != nil;
    _hasDusk = [_bundle URLForResource:@"dusk" withExtension:@"mp4"] != nil;
    self.animationTimeInterval = 60; // AVFoundation controls playback, not this timer.
    self.wantsLayer = YES;
    _poster = [CALayer layer];
    _poster.contentsGravity = kCAGravityResizeAspectFill;
    _poster.masksToBounds = YES;
    _video = [AVPlayerLayer playerLayerWithPlayer:nil];
    _video.videoGravity = AVLayerVideoGravityResizeAspectFill;
    for (CALayer *layer in @[_poster, _video]) {
        layer.frame = self.bounds;
        layer.autoresizingMask = kCALayerWidthSizable | kCALayerHeightSizable;
        [self.layer addSublayer:layer];
    }
    [self animateOneFrame];
#ifdef SP_TITLE_IMAGE
    self.layer.masksToBounds = YES;
    [self positionTitle];
#endif
    return self;
}

#ifdef SP_TITLE_IMAGE
// Keep the original caption visible and the mobile side controls off the Mac.
- (void)positionTitle {
    if (!_poster) return;
    CGRect box = self.bounds;
    CGFloat height = MAX(box.size.height, box.size.width * 0.695);
    if (self.layer.geometryFlipped) box.origin.y -= height - box.size.height;
    box.size.height = height;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _poster.frame = box;
    [CATransaction commit];
}

- (void)layout {
    [super layout];
    [self positionTitle];
}
#endif

- (void)clearPlayer {
    [_video.player pause];
    [_loop disableLooping];
    _video.player = nil;
    _loop = nil;
}

- (void)showHour:(NSInteger)hour {
    NSString *scene = @"day";
    if (_hasNight && (hour < 6 || hour >= (_hasDusk ? 19 : 18))) scene = @"night";
    else if (_hasDusk && hour >= 16) scene = @"dusk";
    if ([_scene isEqualToString:scene]) return;
    [self clearPlayer];
    _scene = scene;

    // Keep a still underneath while the clip starts or if decoding stops.
    NSURL *url = [_bundle URLForResource:scene withExtension:@"png"]
              ?: [_bundle URLForResource:scene withExtension:@"jpg"];
    NSImage *image = [[NSImage alloc] initWithContentsOfURL:url];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _poster.contents = (__bridge id)[image CGImageForProposedRect:NULL context:nil hints:nil];
    [CATransaction commit];

    NSURL *movie = [_bundle URLForResource:scene withExtension:@"mp4"];
    if (!movie || !self.isAnimating) return;
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:movie options:@{
        AVURLAssetReferenceRestrictionsKey: @(AVAssetReferenceRestrictionForbidAll)
    }];
    AVQueuePlayer *player = [[AVQueuePlayer alloc] init];
    player.muted = YES;
    player.allowsExternalPlayback = NO;
    _loop = [AVPlayerLooper playerLooperWithPlayer:player
                                      templateItem:[AVPlayerItem playerItemWithAsset:asset]];
    _video.player = player;
    [player play];
}

- (void)animateOneFrame {
    [self showHour:[NSCalendar.currentCalendar component:NSCalendarUnitHour fromDate:NSDate.date]];
}

- (void)startAnimation {
    [super startAnimation];
    _scene = nil;
    [self animateOneFrame];
}

- (void)stopAnimation {
    [self clearPlayer];
    [super stopAnimation];
}

- (void)dealloc {
    [self clearPlayer];
}
@end
