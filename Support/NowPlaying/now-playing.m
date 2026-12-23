#import <Foundation/Foundation.h>
#import <dlfcn.h>

typedef void (*GetNowPlayingInfo)(dispatch_queue_t, void (^)(NSDictionary *));

static GetNowPlayingInfo getNowPlayingInfo;
static NSData *lastArtwork;

static void emitArtwork(void) {
    getNowPlayingInfo(dispatch_get_main_queue(), ^(NSDictionary *info) {
        NSData *artwork = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
        if (artwork.length == 0 || [artwork isEqualToData:lastArtwork]) return;
        lastArtwork = artwork;
        printf("%s\n", [artwork base64EncodedStringWithOptions:0].UTF8String);
        fflush(stdout);
    });
}

void now_playing_run(void *perl, void *cv) {
    void *mediaRemote = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    getNowPlayingInfo = (GetNowPlayingInfo)dlsym(mediaRemote, "MRMediaRemoteGetNowPlayingInfo");
    if (!getNowPlayingInfo) exit(2);

    dispatch_source_t poll = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(poll, DISPATCH_TIME_NOW, NSEC_PER_SEC, NSEC_PER_SEC / 4);
    dispatch_source_set_event_handler(poll, ^{ emitArtwork(); });
    dispatch_resume(poll);

    dispatch_source_t parent = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, STDIN_FILENO, 0, dispatch_get_main_queue());
    dispatch_source_set_event_handler(parent, ^{
        char buffer[64];
        if (read(STDIN_FILENO, buffer, sizeof buffer) <= 0) exit(0);
    });
    dispatch_resume(parent);

    CFRunLoopRun();
}
