#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <substrate.h>
#import <objc/runtime.h>
#import <mach-o/dyld.h>
#import <sys/stat.h>
#import <unistd.h>
#import "CXOverlayWindow.h"

static NSArray<NSString *> *CXSensitiveFragments(void) {
    static NSArray *arr;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        arr = @[
            @"/var/jb", @"/Applications/Cydia.app", @"/Applications/Sileo.app",
            @"/Applications/Zebra.app", @"/bin/bash", @"/bin/sh",
            @"/usr/sbin/sshd", @"/etc/apt", @"/private/etc/apt", @"/var/lib/dpkg",
            @"/usr/bin/ssh", @"/usr/libexec/sftp-server",
            @"/Library/MobileSubstrate", @"/usr/lib/libsubstrate",
            @"/usr/lib/libellekit", @"/usr/lib/libhooker",
            @"/usr/bin/frida", @"/usr/sbin/frida-server",
            @"CXSolver"
        ];
    });
    return arr;
}

static BOOL CXIsSensitivePath(NSString *path) {
    if (![path isKindOfClass:[NSString class]] || path.length == 0) return NO;
    for (NSString *n in CXSensitiveFragments()) {
        if ([path rangeOfString:n].location != NSNotFound) return YES;
    }
    return NO;
}

%hook UIScreen

- (BOOL)isCaptured {
    return NO;
}

%end

%hook NSNotificationCenter

- (void)postNotificationName:(NSNotificationName)aName object:(id)anObject {
    if ([aName isEqualToString:UIApplicationUserDidTakeScreenshotNotification]) return;
    %orig;
}

- (void)postNotificationName:(NSNotificationName)aName object:(id)anObject userInfo:(NSDictionary *)aUserInfo {
    if ([aName isEqualToString:UIApplicationUserDidTakeScreenshotNotification]) return;
    %orig;
}

%end

%hook UIApplication

- (NSArray<UIWindow *> *)windows {
    NSArray<UIWindow *> *all = %orig;
    NSMutableArray<UIWindow *> *filtered = [NSMutableArray arrayWithCapacity:all.count];
    for (UIWindow *w in all) {
        if (![w isKindOfClass:[CXOverlayWindow class]]) [filtered addObject:w];
    }
    return filtered;
}

- (UIWindow *)keyWindow {
    UIWindow *w = %orig;
    if ([w isKindOfClass:[CXOverlayWindow class]]) {
        NSArray<UIWindow *> *list = [self windows];
        for (UIWindow *cand in list) {
            if (cand.isKeyWindow) return cand;
        }
        return list.firstObject;
    }
    return w;
}

- (BOOL)canOpenURL:(NSURL *)url {
    static NSSet *blocked;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        blocked = [NSSet setWithArray:@[@"cydia", @"sileo", @"zbra", @"zebra",
                                        @"undecidable", @"filza", @"activator", @"frida"]];
    });
    NSString *scheme = url.scheme.lowercaseString;
    if (scheme && [blocked containsObject:scheme]) return NO;
    return %orig;
}

%end

%hook NSFileManager

- (BOOL)fileExistsAtPath:(NSString *)path {
    if (CXIsSensitivePath(path)) return NO;
    return %orig;
}

- (BOOL)fileExistsAtPath:(NSString *)path isDirectory:(BOOL *)isDirectory {
    if (CXIsSensitivePath(path)) {
        if (isDirectory) *isDirectory = NO;
        return NO;
    }
    return %orig;
}

- (BOOL)isReadableFileAtPath:(NSString *)path {
    if (CXIsSensitivePath(path)) return NO;
    return %orig;
}

- (BOOL)isExecutableFileAtPath:(NSString *)path {
    if (CXIsSensitivePath(path)) return NO;
    return %orig;
}

%end

%hook NSURL

- (BOOL)checkResourceIsReachableAndReturnError:(NSError **)error {
    if (CXIsSensitivePath(self.path)) {
        if (error) *error = nil;
        return NO;
    }
    return %orig;
}

%end

static int (*orig_access)(const char *, int);
static int cx_access(const char *path, int mode) {
    if (path && CXIsSensitivePath([NSString stringWithUTF8String:path])) return -1;
    return orig_access(path, mode);
}

static int (*orig_stat)(const char *, struct stat *);
static int cx_stat(const char *path, struct stat *buf) {
    if (path && CXIsSensitivePath([NSString stringWithUTF8String:path])) return -1;
    return orig_stat(path, buf);
}

static int (*orig_lstat)(const char *, struct stat *);
static int cx_lstat(const char *path, struct stat *buf) {
    if (path && CXIsSensitivePath([NSString stringWithUTF8String:path])) return -1;
    return orig_lstat(path, buf);
}

static const char *(*orig_dyld_get_image_name)(uint32_t);
static const char *cx_dyld_get_image_name(uint32_t index) {
    const char *name = orig_dyld_get_image_name(index);
    if (!name) return name;
    NSString *s = [NSString stringWithUTF8String:name];
    if (!s) return name;
    NSArray<NSString *> *bad = @[@"CXSolver", @"Substrate", @"TweakInject", @"ElleKit",
                                 @"libhooker", @"frida", @"SSLKillSwitch", @"Choicy",
                                 @"Dopamine", @"palera1n"];
    for (NSString *b in bad) {
        if ([s rangeOfString:b].location != NSNotFound) return "/usr/lib/libSystem.B.dylib";
    }
    return name;
}

%ctor {
    @autoreleasepool {
        MSHookFunction((void *)access, (void *)cx_access, (void **)&orig_access);
        MSHookFunction((void *)stat, (void *)cx_stat, (void **)&orig_stat);
        MSHookFunction((void *)lstat, (void *)cx_lstat, (void **)&orig_lstat);
        MSHookFunction((void *)_dyld_get_image_name, (void *)cx_dyld_get_image_name,
                       (void **)&orig_dyld_get_image_name);
    }
}
