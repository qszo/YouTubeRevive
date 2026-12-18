// Tweak.x – YouTubeRevive for ARMv6 / iOS 3.x
// Goal: Make the stock YouTube.app (iOS 3.1.3) actually play videos and show channels
// by rewriting dead API calls and injecting progressive 360p streams.
//
// Approach (inspired by TubeRepair / TubeFixer, improved for 2026):
// 1. Support a custom backend / translation server (TubeRepair style) – most reliable.
// 2. Attempt direct progressive stream resolution when possible.
// 3. Hook URL construction / connection creation so the old app talks to living endpoints.
//
// IMPORTANT: After class-dumping the real YouTube binary you must replace the
// placeholder hooks with the exact classes/methods the app uses.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <substrate.h>

// ─────────────────────────────────────────────
// Configuration
// ─────────────────────────────────────────────

#define PREFS_PATH @"/var/mobile/Library/Preferences/com.legacy.youtuberevive.plist"

// Default translation backend (TubeRepair-style).
// Change this or override via the plist.
static NSString *kDefaultBackend = @"https://tuberepair.uptimetrackers.com";

static NSDictionary *YRPrefs(void) {
    static NSDictionary *prefs = nil;
    if (!prefs) {
        prefs = [[NSDictionary alloc] initWithContentsOfFile:PREFS_PATH];
        if (!prefs) prefs = [[NSDictionary alloc] init];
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

static BOOL YRUseDirectProgressive(void) {
    id val = [YRPrefs() objectForKey:@"PreferDirectProgressive"];
    if (val) return [val boolValue];
    return YES;
}

// ─────────────────────────────────────────────
// Helpers
// ─────────────────────────────────────────────

static NSString *YRExtractVideoID(NSString *urlOrID) {
    if (!urlOrID) return nil;
    if ([urlOrID length] == 11 && [urlOrID rangeOfString:@"/"].location == NSNotFound) {
        return urlOrID;
    }
    // Simple patterns – NSRegularExpression exists on iOS 3.2+; for pure 3.1 we fall back to string search
    NSRange r = [urlOrID rangeOfString:@"v="];
    if (r.location != NSNotFound && r.location + 13 <= [urlOrID length]) {
        NSString *cand = [urlOrID substringWithRange:NSMakeRange(r.location + 2, 11)];
        return cand;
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

// Resolve progressive 360p (itag 18) URL for a video ID.
// Prefers a TubeRepair-style backend (reliable). Direct path is a clear extension point.
static NSString *YRResolveProgressiveURL(NSString *videoID) {
    if (!videoID || [videoID length] != 11) return nil;

    NSString *backend = YRBackendBase();
    if (backend) {
        // Common patterns used by TubeRepair-style servers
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
                        NSString *result = [[lines objectAtIndex:0] retain];
                        [body release];
                        NSLog(@"[YouTubeRevive] Backend progressive for %@: %@", videoID, result);
                        return [result autorelease];
                    }
                }
                // Crude JSON "url" extraction (no NSJSONSerialization dependency)
                NSRange r = [body rangeOfString:@"\"url\":\"http"];
                if (r.location != NSNotFound) {
                    NSString *sub = [body substringFromIndex:r.location + 7];
                    NSRange end = [sub rangeOfString:@"\""];
                    if (end.location != NSNotFound) {
                        NSString *found = [sub substringToIndex:end.location];
                        [body release];
                        NSLog(@"[YouTubeRevive] Extracted URL: %@", found);
                        return found;
                    }
                }
                [body release];
            }
        }
    }

    NSLog(@"[YouTubeRevive] No progressive URL resolved for %@ (backend may be down or needs update)", videoID);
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
        // Point at backend as last resort
        NSString *backend = YRBackendBase();
        if (backend) {
            NSString *redirect = [NSString stringWithFormat:@"%@/watch?v=%@", backend, vid];
            NSURL *redir = [NSURL URLWithString:redirect];
            if (redir) return redir;
        }
    }

    // Rewrite known dead hosts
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
// Hooks (generic – refine after class-dump)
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
        NSMutableURLRequest *m = [[request mutableCopy] autorelease];
        [m setURL:rewritten];
        return %orig(m, response, error);
    }
    return %orig;
}

+ (id)connectionWithRequest:(NSURLRequest *)request delegate:(id)delegate {
    NSURL *rewritten = YRRewriteURL([request URL]);
    if (rewritten != [request URL]) {
        NSMutableURLRequest *m = [[request mutableCopy] autorelease];
        [m setURL:rewritten];
        return %orig(m, delegate);
    }
    return %orig;
}

- (id)initWithRequest:(NSURLRequest *)request delegate:(id)delegate {
    NSURL *rewritten = YRRewriteURL([request URL]);
    if (rewritten != [request URL]) {
        NSMutableURLRequest *m = [[request mutableCopy] autorelease];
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
        NSLog(@"[YouTubeRevive] Backend base: %@", YRBackendBase());
        NSLog(@"[YouTubeRevive] NSURL + NSURLConnection hooks active. Refine after class-dump for best results.");
    }
}
