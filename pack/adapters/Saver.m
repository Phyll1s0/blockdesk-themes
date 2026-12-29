// Compiled only from the importer's trusted copy. All resource names are fixed.
#import <ScreenSaver/ScreenSaver.h>
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

// The importer supplies a distinct Objective-C class name for each installed movie.
@interface SPSceneView : ScreenSaverView
@end

@implementation SPSceneView {
    AVPlayerLayer *_video;
    AVPlayerLooper *_loop;
}

- (instancetype)initWithFrame:(NSRect)frame isPreview:(BOOL)preview {
    if (!(self = [super initWithFrame:frame isPreview:preview])) return nil;
    self.wantsLayer = YES;
    self.animationTimeInterval = 60; // AVFoundation controls playback.
    NSURL *url = [[NSBundle bundleForClass:self.class] URLForResource:@"poster" withExtension:@"png"];
    NSImage *image = [[NSImage alloc] initWithContentsOfURL:url];
    CALayer *poster = [CALayer layer];
    poster.contents = (__bridge id)[image CGImageForProposedRect:NULL context:nil hints:nil];
    poster.contentsGravity = kCAGravityResizeAspectFill;
    poster.masksToBounds = YES;
    _video = [AVPlayerLayer playerLayerWithPlayer:nil];
    _video.videoGravity = AVLayerVideoGravityResizeAspectFill;
    for (CALayer *layer in @[poster, _video]) {
        layer.frame = self.bounds;
        layer.autoresizingMask = kCALayerWidthSizable | kCALayerHeightSizable;
        [self.layer addSublayer:layer];
    }
    return self;
}

- (void)startAnimation {
    if (_video.player) return;
    [super startAnimation];
    NSURL *movie = [[NSBundle bundleForClass:self.class] URLForResource:@"aerial" withExtension:@"mov"];
    if (!movie) return;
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

- (void)stopAnimation {
    [_video.player pause];
    [_loop disableLooping];
    _video.player = nil;
    _loop = nil;
    [super stopAnimation];
}

- (void)dealloc {
    [_video.player pause];
    [_loop disableLooping];
}
@end
