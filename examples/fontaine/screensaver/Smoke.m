// Private test host, not a system screen-saver session. No windows or preference changes.
#import <ScreenSaver/ScreenSaver.h>
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

@interface ScreenSaverView (SkyChecks)
- (void)showHour:(NSInteger)hour;
@end

static void check(BOOL ok, const char *what) {
    if (!ok) {
        fprintf(stderr, "FAIL · %s\n", what);
        exit(1);
    }
}

static void verifyClip(AVPlayer *player, NSString *name) {
    check(player.muted && !player.allowsExternalPlayback, "local silent playback");
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:5];
    while (limit.timeIntervalSinceNow > 0 && !(CMTimeGetSeconds(player.currentTime) > 0)) {
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.05]];
    }
    AVURLAsset *asset = (AVURLAsset *)player.currentItem.asset;
    check([asset.URL.lastPathComponent isEqualToString:name], "clock selection");
    check(player.currentItem.status == AVPlayerItemStatusReadyToPlay &&
          CMTimeGetSeconds(player.currentTime) > 0, "player clock");
}

int main(int argc, char **argv) {
    @autoreleasepool {
        check(argc == 2, "expected a bundle path");
        [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyProhibited];
        NSURL *url = [NSURL fileURLWithPath:@(argv[1]) isDirectory:YES].absoluteURL;
        NSBundle *bundle = [NSBundle bundleWithURL:url];
        Class type = bundle.principalClass;
        check([type isSubclassOfClass:ScreenSaverView.class], "principal class");
        ScreenSaverView *view = [[type alloc] initWithFrame:NSMakeRect(0,0,320,180) isPreview:YES];
        [view startAnimation];
        [view showHour:6];
        CALayer *poster = view.layer.sublayers.firstObject;
        AVPlayerLayer *video = (AVPlayerLayer *)view.layer.sublayers.lastObject;
        check(poster.contents && [poster.contentsGravity isEqual:kCAGravityResizeAspectFill], "poster");
        check([video isKindOfClass:AVPlayerLayer.class] &&
              [video.videoGravity isEqual:AVLayerVideoGravityResizeAspectFill], "video layer");
        view.frame = NSMakeRect(0,0,1440,900);
        [view layoutSubtreeIfNeeded];
        [view.layer layoutIfNeeded];
        check(CGRectEqualToRect(video.frame, view.bounds), "16:9 to 16:10 resize");
#ifdef SP_TITLE_IMAGE
        check(CGRectContainsRect(poster.frame, view.bounds) && poster.frame.size.height > 1000,
              "keep full title and hide partial mobile controls");
#else
        check(CGRectEqualToRect(poster.frame, view.bounds), "poster bounds");
#endif
        if ([bundle URLForResource:@"day" withExtension:@"mp4"]) {
            verifyClip(video.player, @"day.mp4");
            if (getenv("SKY_TEST_LOOP")) {
                AVPlayerItem *first = video.player.currentItem;
                NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:CMTimeGetSeconds(first.duration) + 5];
                while (limit.timeIntervalSinceNow > 0 && first == video.player.currentItem)
                    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.05]];
                check(first != video.player.currentItem, "loop boundary");
                verifyClip(video.player, @"day.mp4");
                puts("PASS · day clip loop");
            }
            BOOL dusk = [bundle URLForResource:@"dusk" withExtension:@"mp4"] != nil;
            BOOL night = [bundle URLForResource:@"night" withExtension:@"mp4"] != nil;
            NSString *evening = dusk ? @"dusk.mp4" : @"day.mp4";
            NSString *overnight = night ? @"night.mp4" : evening;
            // Exercise the real clock selector without changing the Mac's time.
            // An unchanged time slot should keep the current loop playing.
            NSArray *slots = @[@15, @16, @17, @18, @19, @23, @0, @5, @6];
            NSArray *expected = @[@"day.mp4", evening, evening,
                                  (dusk ? evening : overnight), overnight, overnight,
                                  (night ? overnight : @"day.mp4"),
                                  (night ? overnight : @"day.mp4"), @"day.mp4"];
            NSString *previous = @"day.mp4";
            for (NSUInteger i = 0; i < slots.count; i++) {
                AVPlayer *before = video.player;
                [view showHour:[slots[i] integerValue]];
                verifyClip(video.player, expected[i]);
                if ([previous isEqualToString:expected[i]])
                    check(video.player == before, "same phase must not restart playback");
                previous = expected[i];
            }
            puts("PASS · clock boundaries, midnight, morning and continuous playback within a phase");
        } else {
            check(!video.player, "still image without a player");
        }
        [view stopAnimation];
        check(!video.player && !view.isAnimating, "player shutdown");
        puts("PASS · offscreen preview, local media, aspect fill and shutdown");
    }
    return 0;
}
