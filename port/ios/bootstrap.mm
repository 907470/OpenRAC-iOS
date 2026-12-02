// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 the OpenRAC contributors

#include <cstdlib>

#import "ios/launcher.h"
#import "ios/prepare.h"
#include "platform/ios.h"

#import <GameController/GameController.h>
#import <UIKit/UIKit.h>

namespace {
bool prepared(NSURL* folder, NSDictionary* engine) {
    NSFileManager* files = NSFileManager.defaultManager;
    NSDictionary* boot = [files
        attributesOfItemAtPath:
            [folder URLByAppendingPathComponent:[NSString stringWithFormat:@"iso_data/%@/%@",
                                                                           engine[@"game"],
                                                                           engine[@"bootFile"]]]
                .path
                         error:nil];
    NSDictionary* disc = [files
        attributesOfItemAtPath:
            [folder URLByAppendingPathComponent:[NSString stringWithFormat:@"iso_data/%@/disc.iso",
                                                                           engine[@"game"]]]
                .path
                         error:nil];
    return
        [boot[NSFileSize] unsignedLongLongValue] == [engine[@"bootSize"] unsignedLongLongValue] &&
        [disc[NSFileSize] unsignedLongLongValue] == [engine[@"discSize"] unsignedLongLongValue] &&
        [files fileExistsAtPath:[folder URLByAppendingPathComponent:engine[@"readyFile"]].path];
}

}  // namespace

@interface OpenRACImportController : GCEventViewController
@property(nonatomic, strong) NSURL* destination;
@property(nonatomic, strong) NSDictionary* engine;
@property(nonatomic) BOOL ready;
@property(nonatomic, copy) void (^importProgress)(NSString*);
@property(nonatomic, copy) void (^importCompletion)(BOOL, NSString*);
- (void)importSource:(NSURL*)source;
@end

@implementation OpenRACImportController

- (void)viewDidLoad {
    [super viewDidLoad];
    // Route controller input to GCController profiles instead of WebKit's responder chain.
    self.controllerUserInteractionEnabled = NO;
    __weak OpenRACImportController* weakSelf = self;
    self.view = openrac_launcher_view(
        self,
        self.destination,
        ^{
          weakSelf.ready = YES;
        },
        ^(NSURL* source, void (^progress)(NSString*), void (^completion)(BOOL, NSString*)) {
          OpenRACImportController* owner = weakSelf;
          owner.importProgress = progress;
          owner.importCompletion = completion;
          [owner importSource:source];
        }
    );
}

// A plain-text record of every import step, kept in Files > OpenRAC > import-log.txt, so a failure
// can be read (and sent) even when the page did not show it.
static void import_log(NSString* line) {
    NSURL* documents = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory
                                                            inDomains:NSUserDomainMask].firstObject;
    NSURL* folder = [documents URLByAppendingPathComponent:@"OpenRAC" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    NSString* path = [folder URLByAppendingPathComponent:@"import-log.txt"].path;
    NSString* stamped = [NSString stringWithFormat:@"%@  %@\n", [NSDate date], line];
    NSFileHandle* h = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!h) {
        [stamped writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
        return;
    }
    [h seekToEndOfFile];
    [h writeData:[stamped dataUsingEncoding:NSUTF8StringEncoding]];
    [h closeFile];
}

- (void)setImportStatus:(NSString*)text {
    NSLog(@"OpenRAC import: %@", text);
    import_log(text);
    if (self.importProgress) {
        self.importProgress(text);
    }
}

- (void)importSource:(NSURL*)source {
    import_log([NSString stringWithFormat:@"Import requested: %@", source.path]);
    BOOL access = [source startAccessingSecurityScopedResource];
    NSNumber* isDirectory = nil;
    [source getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:nil];
    if (isDirectory.boolValue && !prepared(source, self.engine)) {
        NSString* message = @"This folder does not hold prepared data for the included engine. "
                            @"Choose the data folder of your OpenRAC install.";
        if (self.importCompletion) {
            self.importCompletion(NO, message);
            self.importCompletion = nil;
            self.importProgress = nil;
        }
        if (access) {
            [source stopAccessingSecurityScopedResource];
        }
        return;
    }
    NSNumber* freeBytes = nil;
    [[self.destination URLByDeletingLastPathComponent]
        getResourceValue:&freeBytes
                  forKey:NSURLVolumeAvailableCapacityForImportantUsageKey
                   error:nil];
    NSNumber* sourceBytes = nil;
    [source getResourceValue:&sourceBytes forKey:NSURLFileSizeKey error:nil];
    const unsigned long long required =
        isDirectory.boolValue ? 6ULL * 1024 * 1024 * 1024
                              : 2 * sourceBytes.unsignedLongLongValue + 2ULL * 1024 * 1024 * 1024;
    if (freeBytes && freeBytes.unsignedLongLongValue < required) {
        NSString* message = [NSString stringWithFormat:
            @"Not enough free space to set this game up: it needs about %.1f GB free and this device has %.1f GB. "
            @"Free some space in Files, then try again. No existing file was changed.",
            required / 1e9, freeBytes.unsignedLongLongValue / 1e9];
        if (self.importCompletion) {
            import_log([@"Stopped: " stringByAppendingString:message]);
            self.importCompletion(NO, message);
            self.importCompletion = nil;
            self.importProgress = nil;
        }
        if (access) {
            [source stopAccessingSecurityScopedResource];
        }
        return;
    }
    [self setImportStatus:@"Importing the game… keep the app open."];
    BOOL previousIdle = UIApplication.sharedApplication.idleTimerDisabled;
    UIApplication.sharedApplication.idleTimerDisabled = YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
      NSError* error = nil;
      NSURL* staging = [[self.destination URLByDeletingLastPathComponent]
          URLByAppendingPathComponent:[@"Import-" stringByAppendingString:NSUUID.UUID.UUIDString]];
      NSFileManager* files = NSFileManager.defaultManager;
      BOOL copied;
      if (isDirectory.boolValue) {
          copied = [files copyItemAtURL:source toURL:staging error:&error];
      } else {
          NSURL* isoFolder =
              [staging URLByAppendingPathComponent:[NSString stringWithFormat:@"iso_data/%@",
                                                                              self.engine[@"game"]]
                                       isDirectory:YES];
          copied = [files createDirectoryAtURL:isoFolder
                   withIntermediateDirectories:YES
                                    attributes:nil
                                         error:&error];
          if (copied) {
              // The picker already copied the file into this app's temporary folder: move it
              // rather than hold a second 4 GB copy.
              NSURL* target = [isoFolder URLByAppendingPathComponent:@"disc.iso"];
              BOOL ours = [source.path hasPrefix:NSTemporaryDirectory()]
                       || [source.path hasPrefix:NSHomeDirectory()];
              copied = ours ? [files moveItemAtURL:source toURL:target error:&error]
                            : [files copyItemAtURL:source toURL:target error:&error];
              if (!copied && ours) {
                  error = nil;
                  copied = [files copyItemAtURL:source toURL:target error:&error];
              }
          }
          if (!copied) {
              import_log([@"Moving the disc into place failed: " stringByAppendingString:error.localizedDescription ?: @"no message"]);
          }
          if (copied && !openrac_import_cancelled()) {
              import_log(@"Disc in place; starting the Python importer.");
              copied = openrac_prepare_disc(
                  staging,
                  self.engine,
                  ^(NSString* message) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                      [self setImportStatus:message];
                    });
                  },
                  &error
              );
          }
      }
      if (openrac_import_cancelled()) {
          copied = NO;
          error =
              [NSError errorWithDomain:NSCocoaErrorDomain
                                  code:NSUserCancelledError
                              userInfo:@{
                                  NSLocalizedDescriptionKey:
                                      @"Importation annulée. Votre copie précédente est conservée."
                              }];
      }
      if (copied) {
          // Keep any interrupted import recoverable instead of overwriting or deleting it.
          NSURL* previous = nil;
          if ([files fileExistsAtPath:self.destination.path]) {
              previous = [[self.destination URLByDeletingLastPathComponent]
                  URLByAppendingPathComponent:[@"Previous-import-"
                                                  stringByAppendingString:NSUUID.UUID.UUIDString]];
              copied = [files moveItemAtURL:self.destination toURL:previous error:&error];
          }
          if (copied) {
              copied = [files moveItemAtURL:staging toURL:self.destination error:&error];
              if (!copied && previous) {
                  [files moveItemAtURL:previous toURL:self.destination error:nil];
              }
          }
      }
      if (access) {
          [source stopAccessingSecurityScopedResource];
      }
      dispatch_async(dispatch_get_main_queue(), ^{
        if (self.importCompletion) {
            self.importCompletion(copied, error.localizedDescription);
            self.importCompletion = nil;
            self.importProgress = nil;
        } else {
            self.ready = copied;
        }
        NSLog(@"OpenRAC import: %@", copied ? @"The game is ready." : error.localizedDescription);
        import_log(copied ? @"The game is ready." : [@"Stopped: " stringByAppendingString:error.localizedDescription ?: @"no message"]);
        UIApplication.sharedApplication.idleTimerDisabled = previousIdle;
      });
    });
}

@end

namespace openrac::platform {
std::vector<std::string> ios_arguments() {
    @autoreleasepool {
        NSURL* documents = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory
                                                                inDomains:NSUserDomainMask]
                               .firstObject;
        NSDictionary* engine = [openrac_ios_bundle()[@"engines"] firstObject];
        if (![engine[@"target"] isEqualToString:@OPENRAC_IOS_GAME]) {
            std::abort();
        }
        NSString* game = engine[@"game"];
        NSURL* data = [documents
            URLByAppendingPathComponent:[NSString stringWithFormat:@"OpenRAC/active/%@/data", game]
                            isDirectory:YES];
        NSFileManager* files = NSFileManager.defaultManager;
        [files createDirectoryAtURL:[data URLByDeletingLastPathComponent]
            withIntermediateDirectories:YES
                             attributes:nil
                                  error:nil];
        NSURL* previous = [documents URLByAppendingPathComponent:@"data" isDirectory:YES];
        if (![files fileExistsAtPath:data.path] && prepared(previous, engine)) {
            [files moveItemAtURL:previous toURL:data error:nil];
        }
        {
            OpenRACImportController* importer = [[OpenRACImportController alloc] init];
            importer.destination = data;
            importer.engine = engine;
            UIWindowScene* scene = nil;
            for (UIScene* candidate in UIApplication.sharedApplication.connectedScenes) {
                if ([candidate isKindOfClass:UIWindowScene.class]) {
                    scene = (UIWindowScene*)candidate;
                    break;
                }
            }
            UIWindow* window = scene ? [[UIWindow alloc] initWithWindowScene:scene]
                                     : [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
            window.rootViewController = importer;
            [window makeKeyAndVisible];
            while (!importer.ready) {
                @autoreleasepool {
                    [NSRunLoop.currentRunLoop
                        runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
                }
            }
            window.hidden = YES;
        }
        std::string root = data.path.UTF8String;
        return {
            "OpenRAC",
            "--data",
            root,
            "--levels",
            root + "/" + std::string([engine[@"levels"] UTF8String]),
            "--window",
            "--no-mods"
        };
    }
}
}  // namespace openrac::platform
