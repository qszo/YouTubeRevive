// Tweak.x – YouTubeRevive for ARMv6 / iOS 3.x (pure ARC)
// Rewrites dead YouTube API calls and injects progressive 360p streams.
// Inspired by TubeRepair / TubeFixer, updated for 2026.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <substrate.h>

// ─────────────────────────────────────────────
// Configuration
// ─────────────────────────────────────────────

#define PREFS_PATH @"/var/mobile/Library/Preferences/com.legacy.youtuberevive.plist"

static NSString *kDefaultBackend = @"https://tuberepair.uptimetrackers.com";

static NSDictionary *YRPrefs(void) {
    static NSDictionary *prefs = nil;
    if (!prefs) {
        prefs = [NSDictionary dictionaryWithContentsOfFile:PREFS_PATH];
        if (!prefs) prefs = [NSDictionary dictionary];
    }
    return prefs;
}

static NSString *YRBackendBase(void) {
    NSString *custom = [YRPrefs() objectForKey:@"CustomBackendURL"];
    if ([custom isKindOfClass:[NSString class]] && [custom length] > 8) {
        return custom;
    }
    return kDefaultBackend;
}

// ─────────────────────────────────────────────
// Helpers
// ─────────────────────────────────────────────

static NSString *YRExtractVideoID(NSString *urlOrID) {
    if (!urlOrID) return nil;
    if ([urlOrID length] == 11 && [urlOrID rangeOfString:@"/"].location == NSNotFound) {
        return urlOrID;
    }
    NSRange r = [urlOrID rangeOfString:@"v="];
    if (r.location != NSNotFound && r.location + 13 <= [urlOrID length]) {
        return [urlOrID substringWithRange:NSMakeRange(r.location + 2, 11)];
    }
    r = [urlOrID rangeOfString:@"youtu.be/"];
    if (r.location != NSNotFound && r.location + 20 <= [urlOrID length]) {
        return [urlOrID substringWithRange:NSMakeRange(r.location + 9, 11)];
    }
    r = [urlOrID rangeOfString:@"/embed/"];
    if (r.location != NSNotFound && r.location + 18 <= [urlOrID length]) {
        return [urlOrID substringWithRange:NSMakeRange(r.location + 7, 11)];
    }
    return nil;
}

static NSData *YRSimpleGET(NSString *urlString, NSError **outError) {
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) return nil;

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    [req setHTTPMethod:@"GET"];
    [req setTimeoutInterval:20.0];
    [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 3_1_3 like Mac OS X) AppleWebKit/528.18 (KHTML, like Gecko) Mobile/7E18" forHTTPHeaderField:@"User-Agent"];

    NSURLResponse *resp = nil;
    NSError *err = nil;
    NSData *data = [NSURLConnection sendSynchronousRequest:req returningResponse:&resp error:&err];
    if (outError) *outError = err;
    return data;
}

static NSString *YRResolveProgressiveURL(NSString *videoID) {
    if (!videoID || [videoID length] != 11) return nil;

    NSString *backend = YRBackendBase();
    if (!backend) return nil;

    NSArray *paths = [NSArray arrayWithObjects:
        [NSString stringWithFormat:@"%@/getvideo/%@", backend, videoID],
        [NSString stringWithFormat:@"%@/api/getvideo?id=%@", backend, videoID],
        [NSString stringWithFormat:@"%@/watch?v=%@", backend, videoID],
        nil];

    for (NSString *tryURL in paths) {
        NSError *err = nil;
        NSData *data = YRSimpleGET(tryURL, &err);
        if (data && [data length] > 20) {
            NSString *body = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            if ([body hasPrefix:@"http"]) {
                NSArray *lines = [body componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
                if ([lines count] > 0 && [[lines objectAtIndex:0] hasPrefix:@"http"]) {
                    NSString *result = [lines objectAtIndex:0];
                    NSLog(@"[YouTubeRevive] Backend progressive for %@: %@", videoID, result);
                    return result;
                }
            }
            // Crude JSON "url" extraction
            NSRange r = [body rangeOfString:@"\"url\":\"http"];
            if (r.location != NSNotFound) {
                NSString *sub = [body substringFromIndex:r.location + 7];
                NSRange end = [sub rangeOfString:@"\""];
                if (end.location != NSNotFound) {
                    NSString *found = [sub substringToIndex:end.location];
                    NSLog(@"[YouTubeRevive] Extracted URL: %@", found);
                    return found;
                }
            }
        }
    }

    NSLog(@"[YouTubeRevive] No progressive URL resolved for %@", videoID);
    return nil;
}

// ─────────────────────────────────────────────
// Core URL rewriter
// ─────────────────────────────────────────────

static NSURL *YRRewriteURL(NSURL *original) {
    if (!original) return original;
    NSString *abs = [original absoluteString];
    if (!abs) return original;

    NSString *vid = YRExtractVideoID(abs);
    if (vid) {
        NSString *progressive = YRResolveProgressiveURL(vid);
        if (progressive) {
            NSURL *newURL = [NSURL URLWithString:progressive];
            if (newURL) {
                NSLog(@"[YouTubeRevive] Rewrote video → %@", progressive);
                return newURL;
            }
        }
        NSString *backend = YRBackendBase();
        if (backend) {
            NSString *redirect = [NSString stringWithFormat:@"%@/watch?v=%@", backend, vid];
            NSURL *redir = [NSURL URLWithString:redirect];
            if (redir) return redir;
        }
    }

    NSString *host = [original host];
    if (host) {
        NSArray *dead = [NSArray arrayWithObjects:
                          @"gdata.youtube.com", @"www.youtube.com", @"youtube.com",
                          @"s.youtube.com", @"www.google.com", nil];
        for (NSString *d in dead) {
            if ([host rangeOfString:d].location != NSNotFound) {
                NSString *backend = YRBackendBase();
                if (backend) {
                    NSString *path = [original path] ?: @"/";
                    NSString *query = [original query];
                    NSString *newAbs = [NSString stringWithFormat:@"%@%@%@",
                        backend, path,
                        query ? [NSString stringWithFormat:@"?%@", query] : @""];
                    NSURL *rewritten = [NSURL URLWithString:newAbs];
                    if (rewritten) {
                        NSLog(@"[YouTubeRevive] Host rewrite %@ → %@", abs, newAbs);
                        return rewritten;
                    }
                }
            }
        }
    }
    return original;
}

// ─────────────────────────────────────────────
// Hooks
// ─────────────────────────────────────────────

%hook NSURL

+ (id)URLWithString:(NSString *)URLString {
    return YRRewriteURL(%orig);
}

+ (id)URLWithString:(NSString *)URLString relativeToURL:(NSURL *)baseURL {
    return YRRewriteURL(%orig);
}

- (id)initWithString:(NSString *)URLString {
    return YRRewriteURL(%orig);
}

%end

%hook NSURLConnection

+ (NSData *)sendSynchronousRequest:(NSURLRequest *)request returningResponse:(NSURLResponse **)response error:(NSError **)error {
    NSURL *rewritten = YRRewriteURL([request URL]);
    if (rewritten != [request URL]) {
        NSMutableURLRequest *m = [request mutableCopy];
        [m setURL:rewritten];
        return %orig(m, response, error);
    }
    return %orig;
}

+ (id)connectionWithRequest:(NSURLRequest *)request delegate:(id)delegate {
    NSURL *rewritten = YRRewriteURL([request URL]);
    if (rewritten != [request URL]) {
        NSMutableURLRequest *m = [request mutableCopy];
        [m setURL:rewritten];
        return %orig(m, delegate);
    }
    return %orig;
}

- (id)initWithRequest:(NSURLRequest *)request delegate:(id)delegate {
    NSURL *rewritten = YRRewriteURL([request URL]);
    if (rewritten != [request URL]) {
        NSMutableURLRequest *m = [request mutableCopy];
        [m setURL:rewritten];
        return %orig(m, delegate);
    }
    return %orig;
}

%end

%hook UIApplication
- (BOOL)openURL:(NSURL *)url {
    return %orig(YRRewriteURL(url));
}
%end

%ctor {
    @autoreleasepool {
        NSLog(@"[YouTubeRevive] ===== Loaded on iOS %@ =====", [[UIDevice currentDevice] systemVersion]);
        NSLog(@"[YouTubeRevive] Backend: %@", YRBackendBase());
        NSLog(@"[YouTubeRevive] NSURL + NSURLConnection hooks active.");
    }
}
