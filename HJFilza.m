//
//  HJFilza.m
//  H禾锦助手 for FilzaJailedDS 2.2 (iOS 17~18)
//
//  把 WQFiles-hejin.ipa 的全部功能移植到 Filza：
//   · 设置超广角 / 设置画质（11 档）
//   · 幺幺零卡密授权（激活、心跳、DIY 弹窗、到期时间）
//   · 联系我们网页、管理员入口、iPad 适配
//  依靠 Filza 内注入的 FilzaApplySandboxExt.dylib 获得根/沙箱外文件权限。
//

#import "HJShim.h"
#import "HJNewUI.h"
#import "WQLicense.h"
#import "WQLicenseUI.h"
#import "WQLicenseDiag.h"
#import <WebKit/WebKit.h>
#import <objc/runtime.h>
#import <sys/stat.h>
#import <unistd.h>
#import <errno.h>
#import <stdio.h>
#import <string.h>

@interface HJQualityVC : UITableViewController
@end

#pragma mark - 文件与网络工具

static NSString * const HJBackupRoot = @"/var/mobile/Documents/S禾锦助手/备份";

static NSString *HJNetworkErrorText(void) { return @"互联网连接失败，请检查网络。"; }

static BOOL HJIsNetworkError(NSError *error)
{
    if (![error.domain isEqualToString:NSURLErrorDomain]) return NO;
    switch (error.code) {
        case NSURLErrorNotConnectedToInternet:
        case NSURLErrorNetworkConnectionLost:
        case NSURLErrorTimedOut:
        case NSURLErrorCannotConnectToHost:
        case NSURLErrorCannotFindHost:
        case NSURLErrorDNSLookupFailed:
        case NSURLErrorSecureConnectionFailed:
        case NSURLErrorCannotLoadFromNetwork:
        case NSURLErrorDataNotAllowed:
            return YES;
        default:
            return NO;
    }
}

static NSData *HJDownload(NSString *urlString, NSString **errorText)
{
    if (errorText) *errorText = nil;
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) { if (errorText) *errorText = @"下载地址无效"; return nil; }
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.timeoutIntervalForRequest = 30;
        config.HTTPCookieStorage = nil;
        config.HTTPShouldSetCookies = NO;
        config.URLCache = nil;
        session = [NSURLSession sessionWithConfiguration:config];
    });
    __block NSData *result = nil;
    __block NSString *err = nil;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [[session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error) {
            err = HJIsNetworkError(error) ? HJNetworkErrorText() : error.localizedDescription;
        } else {
            NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
            if (status != 200) err = [NSString stringWithFormat:@"HTTP %ld", (long)status];
            else if (!data.length) err = @"服务器返回空文件";
            else if (data.length > 64u * 1024u * 1024u) err = @"文件超过 64 MB 限制";
            else result = data;
        }
        dispatch_semaphore_signal(done);
    }] resume];
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    if (errorText) *errorText = err;
    return result;
}

// 用 LSApplicationWorkspace 取应用显示名（私有 API 只在运行时查找）。
static NSString *HJAppDisplayName(NSString *bundleID)
{
    Class wsClass = NSClassFromString(@"LSApplicationWorkspace");
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    id workspace = [wsClass performSelector:NSSelectorFromString(@"defaultWorkspace")];
#pragma clang diagnostic pop
    if (!workspace || ![workspace respondsToSelector:NSSelectorFromString(@"applicationProxyForIdentifier:")]) return nil;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    id proxy = [workspace performSelector:NSSelectorFromString(@"applicationProxyForIdentifier:") withObject:bundleID];
#pragma clang diagnostic pop
    if ([proxy respondsToSelector:NSSelectorFromString(@"localizedName")]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        return [proxy performSelector:NSSelectorFromString(@"localizedName")];
#pragma clang diagnostic pop
    }
    return nil;
}

static BOOL HJAppMatches(NSString *bundleID)
{
    for (NSString *want in @[@"com.tencent.tmgp.pubgmhd", @"com.tencent.tmgp.pubgm", @"com.tencent.ig"]) {
        if ([bundleID isEqualToString:want]) return YES;
    }
    NSString *name = HJAppDisplayName(bundleID) ?: @"";
    return [name rangeOfString:@"和平精英"].location != NSNotFound ||
           [name rangeOfString:@"Game for Peace" options:NSCaseInsensitiveSearch].location != NSNotFound ||
           [name rangeOfString:@"PUBG Mobile" options:NSCaseInsensitiveSearch].location != NSNotFound;
}

static NSString *HJFindGameContainer(NSString **outBundleID)
{
    if (outBundleID) *outBundleID = nil;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *ownHome = [NSHomeDirectory() stringByResolvingSymlinksInPath];
    NSString *root = @"/private/var/mobile/Containers/Data/Application";
    NSArray *dirs = [fm contentsOfDirectoryAtPath:root error:nil] ?: @[];
    for (NSString *name in dirs) {
        NSString *path = [root stringByAppendingPathComponent:name];
        if ([[path stringByResolvingSymlinksInPath] isEqualToString:ownHome]) continue;
        BOOL isDir = NO;
        if (![fm fileExistsAtPath:path isDirectory:&isDir] || !isDir) continue;
        NSString *meta = [path stringByAppendingPathComponent:@".com.apple.mobile_container_manager.metadata.plist"];
        NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:meta];
        NSString *bid = info[@"MCMMetadataIdentifier"];
        if (!bid.length || !HJAppMatches(bid)) continue;
        if (outBundleID) *outBundleID = bid;
        return path;
    }
    return nil;
}

static BOOL HJWriteFile(NSString *path, NSData *data, NSString **errorText)
{
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtPath:[path stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:NULL];
    int fd = open(path.fileSystemRepresentation, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) {
        if (errorText) *errorText = [NSString stringWithUTF8String:strerror(errno)] ?: @"写入失败";
        return NO;
    }
    BOOL ok = YES;
    const char *bytes = data.bytes;
    NSUInteger left = data.length;
    while (left > 0) {
        ssize_t written = write(fd, bytes, left);
        if (written <= 0) { ok = NO; break; }
        bytes += written;
        left -= (NSUInteger)written;
    }
    close(fd);
    if (!ok && errorText) *errorText = @"写入文件失败";
    return ok;
}

static BOOL HJMakeReadOnly(NSString *path, NSString **errorText)
{
    if (chmod(path.fileSystemRepresentation, 0444) != 0) {
        if (errorText) *errorText = [NSString stringWithUTF8String:strerror(errno)] ?: @"chmod 失败";
        return NO;
    }
    return YES;
}

// 原子替换：先写同目录临时文件，再 rename，避免写到一半损坏存档。
static BOOL HJReplaceFile(NSString *path, NSData *data, NSString **errorText)
{
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *tmp = [path stringByAppendingString:@".hjtmp"];
    [fm removeItemAtPath:tmp error:NULL];
    NSString *err = nil;
    if (!HJWriteFile(tmp, data, &err)) {
        if (errorText) *errorText = err ?: @"写入临时文件失败";
        return NO;
    }
    if (rename(tmp.fileSystemRepresentation, path.fileSystemRepresentation) != 0) {
        [fm removeItemAtPath:tmp error:NULL];
        if (errorText) *errorText = [NSString stringWithUTF8String:strerror(errno)] ?: @"替换文件失败";
        return NO;
    }
    return YES;
}

static void HJAppendLE32(NSMutableData *data, uint32_t value)
{
    uint8_t b[4] = { (uint8_t)(value & 0xff), (uint8_t)((value >> 8) & 0xff),
                     (uint8_t)((value >> 16) & 0xff), (uint8_t)((value >> 24) & 0xff) };
    [data appendBytes:b length:4];
}

static uint32_t HJReadLE32(NSData *data, NSUInteger offset)
{
    const uint8_t *p = (const uint8_t *)data.bytes + offset;
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static void HJWriteLE32(NSMutableData *data, NSUInteger offset, uint32_t value)
{
    uint8_t b[4] = { (uint8_t)(value & 0xff), (uint8_t)((value >> 8) & 0xff),
                     (uint8_t)((value >> 16) & 0xff), (uint8_t)((value >> 24) & 0xff) };
    [data replaceBytesInRange:NSMakeRange(offset, 4) withBytes:b length:4];
}

static void HJWriteFloat(NSMutableData *data, NSUInteger offset, float value)
{
    uint32_t bits = 0;
    memcpy(&bits, &value, sizeof(bits));
    HJWriteLE32(data, offset, bits);
}

// UE4 FString 正长度为 ANSI，负长度为 UTF-16LE；两种都认，避免游戏重存后匹配失败。
static NSArray<NSData *> *HJNameEncodings(NSString *text)
{
    NSMutableArray *out = [NSMutableArray new];
    NSData *ascii = [text dataUsingEncoding:NSASCIIStringEncoding];
    if (ascii.length) {
        NSMutableData *d = [NSMutableData new];
        HJAppendLE32(d, (uint32_t)ascii.length + 1);
        [d appendData:ascii];
        uint8_t zero = 0;
        [d appendBytes:&zero length:1];
        [out addObject:d];
    }
    NSData *utf16 = [text dataUsingEncoding:NSUTF16LittleEndianStringEncoding];
    if (utf16.length) {
        NSMutableData *d = [NSMutableData new];
        int32_t units = -((int32_t)(utf16.length / 2 + 1));
        HJAppendLE32(d, (uint32_t)units);
        [d appendData:utf16];
        uint8_t zeros[2] = {0, 0};
        [d appendBytes:zeros length:2];
        [out addObject:d];
    }
    return out;
}

// 找出所有匹配字段的值偏移；不再要求唯一，兼容 hasPropertyGuid=1 的 16 字节 GUID。
static NSArray<NSNumber *> *HJFieldOffsets(NSData *data, NSString *name, NSString *type)
{
    NSMutableArray<NSNumber *> *offsets = [NSMutableArray new];
    for (NSData *nameEnc in HJNameEncodings(name)) {
        for (NSData *typeEnc in HJNameEncodings(type)) {
            NSMutableData *needle = [nameEnc mutableCopy];
            [needle appendData:typeEnc];
            NSUInteger cursor = 0;
            while (cursor <= data.length) {
                NSRange r = [data rangeOfData:needle options:0 range:NSMakeRange(cursor, data.length - cursor)];
                if (r.location == NSNotFound) break;
                NSUInteger tagEnd = NSMaxRange(r);
                if (tagEnd + 9 <= data.length) {
                    int32_t size = (int32_t)HJReadLE32(data, tagEnd);
                    uint8_t hasGuid = ((const uint8_t *)data.bytes)[tagEnd + 8];
                    NSUInteger valueOffset = tagEnd + 9 + (hasGuid ? 16 : 0);
                    if (size >= 4 && valueOffset + 4 <= data.length) {
                        NSNumber *n = @(valueOffset);
                        if (![offsets containsObject:n]) [offsets addObject:n];
                    }
                }
                cursor = NSMaxRange(r);
            }
        }
    }
    return offsets;
}

static BOOL HJWriteSavFile(NSString *path, NSData *data, NSString **errorText)
{
    struct stat st;
    mode_t mode = 0644;
    if (stat(path.fileSystemRepresentation, &st) == 0) mode = st.st_mode & 07777;
    if (chmod(path.fileSystemRepresentation, mode | 0600) != 0) {
        if (errorText) *errorText = [NSString stringWithUTF8String:strerror(errno)] ?: @"取消只读失败";
        return NO;
    }
    NSString *err = nil;
    BOOL ok = HJReplaceFile(path, data, &err);
    chmod(path.fileSystemRepresentation, mode);
    if (!ok && errorText) *errorText = err;
    return ok;
}

// 值等于默认值时游戏可能不写该属性，第二次改会“找不到字段”。插到根属性列表
// 的 None 终止符前面即可。
static NSUInteger HJInsertionOffset(NSData *data)
{
    const char noneBytes[] = { 'N', 'o', 'n', 'e', 0 };
    NSRange r = [data rangeOfData:[NSData dataWithBytes:noneBytes length:5]
                          options:NSDataSearchBackwards
                            range:NSMakeRange(0, data.length)];
    if (r.location == NSNotFound || r.location < 4) return NSNotFound;
    if ((int32_t)HJReadLE32(data, r.location - 4) != 5) return NSNotFound;
    return r.location - 4;
}

static BOOL HJInsertField(NSMutableData *data, NSString *name, NSString *type,
                          BOOL isFloat, float floatValue, int32_t intValue)
{
    NSUInteger offset = HJInsertionOffset(data);
    if (offset == NSNotFound) return NO;
    NSArray<NSData *> *nameEnc = HJNameEncodings(name);
    NSArray<NSData *> *typeEnc = HJNameEncodings(type);
    if (!nameEnc.count || !typeEnc.count) return NO;
    NSMutableData *tag = [NSMutableData new];
    [tag appendData:nameEnc[0]];
    [tag appendData:typeEnc[0]];
    HJAppendLE32(tag, 4);
    HJAppendLE32(tag, 0);
    uint8_t zero = 0;
    [tag appendBytes:&zero length:1];
    if (isFloat) {
        uint32_t bits = 0;
        memcpy(&bits, &floatValue, sizeof(bits));
        HJAppendLE32(tag, bits);
    } else {
        HJAppendLE32(tag, (uint32_t)intValue);
    }
    [data replaceBytesInRange:NSMakeRange(offset, 0) withBytes:tag.bytes length:tag.length];
    return YES;
}

// 写入后回读校验：确认值真的落盘。
static BOOL HJVerifySav(NSString *path, NSString *name, NSString *type,
                        BOOL isFloat, float floatValue, int32_t intValue)
{
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data || data.length < 8) return NO;
    NSArray<NSNumber *> *offs = HJFieldOffsets(data, name, type);
    if (!offs.count) return NO;
    for (NSNumber *n in offs) {
        uint32_t raw = HJReadLE32(data, n.unsignedIntegerValue);
        if (isFloat) {
            float got = 0; memcpy(&got, &raw, sizeof(got));
            float diff = got - floatValue; if (diff < 0) diff = -diff;
            if (diff > 0.0001f) return NO;
        } else if ((int32_t)raw != intValue) {
            return NO;
        }
    }
    return YES;
}

// 按字段名列表批量写入 FloatProperty（冲刺/陀螺仪）。值统一为“界面值/100”。
static NSString *HJPatchFloatFields(NSArray<NSString *> *fieldNames, float value, NSString **errorText)
{
    if (errorText) *errorText = nil;
    NSString *bundleID = nil;
    NSString *container = HJFindGameContainer(&bundleID);
    if (!container) {
        if (errorText) *errorText = @"未找到《和平精英》的数据容器，请确认游戏已安装。";
        return nil;
    }
    NSString *dir = [[[[container stringByAppendingPathComponent:@"Documents"]
                       stringByAppendingPathComponent:@"ShadowTrackerExtra"]
                       stringByAppendingPathComponent:@"Saved"]
                       stringByAppendingPathComponent:@"SaveGames"];
    NSFileManager *fm = NSFileManager.defaultManager;
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:dir isDirectory:&isDir] || !isDir) {
        if (errorText) *errorText = @"找不到 SaveGames 目录，游戏可能还没有生成设置文件。";
        return nil;
    }
    NSString *active = [dir stringByAppendingPathComponent:@"Active.sav"];
    NSString *cached = [dir stringByAppendingPathComponent:@"Cached.sav"];
    BOOL hasActive = [fm fileExistsAtPath:active];
    BOOL hasCached = [fm fileExistsAtPath:cached];
    if (!hasActive && !hasCached) {
        if (errorText) *errorText = @"没有找到 Active.sav / Cached.sav，未删除、未从服务器补回任何文件。";
        return nil;
    }
    NSData *activeData = hasActive ? [NSData dataWithContentsOfFile:active] : nil;
    NSData *cachedData = hasCached ? [NSData dataWithContentsOfFile:cached] : nil;
    BOOL activeValid = activeData.length >= 8 && memcmp(activeData.bytes, "GVAS", 4) == 0;
    BOOL cachedValid = cachedData.length >= 8 && memcmp(cachedData.bytes, "GVAS", 4) == 0;
    if (!activeValid && !cachedValid) {
        if (errorText) *errorText = @"存档格式不识别，未做任何修改。";
        return nil;
    }
    NSMutableData *activePatched = activeValid ? [activeData mutableCopy] : nil;
    NSMutableData *cachedPatched = cachedValid ? [cachedData mutableCopy] : nil;
    NSMutableDictionary<NSString *, NSNumber *> *activeCounts = [NSMutableDictionary new];
    NSMutableDictionary<NSString *, NSNumber *> *cachedCounts = [NSMutableDictionary new];
    NSUInteger activeTotal = 0, cachedTotal = 0;
    NSArray<NSNumber *> *emptyOffsets = @[];

    for (NSString *field in fieldNames) {
        NSArray<NSNumber *> *a = activeValid ? HJFieldOffsets(activeData, field, @"FloatProperty") : emptyOffsets;
        NSArray<NSNumber *> *c = cachedValid ? HJFieldOffsets(cachedData, field, @"FloatProperty") : emptyOffsets;
        for (NSNumber *n in a) HJWriteFloat(activePatched, n.unsignedIntegerValue, value);
        for (NSNumber *n in c) HJWriteFloat(cachedPatched, n.unsignedIntegerValue, value);
        if (a.count) {
            activeCounts[field] = @(a.count);
            activeTotal += a.count;
        } else if (activeValid && HJInsertField(activePatched, field, @"FloatProperty", YES, value, 0)) {
            activeCounts[field] = @1;
            activeTotal++;
        }
        if (c.count) {
            cachedCounts[field] = @(c.count);
            cachedTotal += c.count;
        }
    }

    if (activeTotal == 0 && cachedTotal == 0) {
        if (errorText) *errorText = [NSString stringWithFormat:@"Active.sav/Cached.sav 中未找到也无法插入任何目标字段（共 %lu 个），未做任何修改", (unsigned long)fieldNames.count];
        return nil;
    }
    if (activeTotal > 0) {
        NSString *err = nil;
        if (!HJWriteSavFile(active, activePatched, &err)) {
            if (errorText) *errorText = err ?: @"写入 Active.sav 失败";
            return nil;
        }
    }
    if (cachedTotal > 0) {
        NSString *err = nil;
        if (!HJWriteSavFile(cached, cachedPatched, &err)) {
            if (errorText) *errorText = err ?: @"写入 Cached.sav 失败";
            return nil;
        }
    }
    for (NSString *field in fieldNames) {
        NSUInteger ac = activeCounts[field].unsignedIntegerValue;
        NSUInteger cc = cachedCounts[field].unsignedIntegerValue;
        if (ac > 0 && !HJVerifySav(active, field, @"FloatProperty", YES, value, 0)) {
            if (errorText) *errorText = [NSString stringWithFormat:@"Active.sav 回读校验失败：%@ 未写入", field];
            return nil;
        }
        if (cc > 0 && !HJVerifySav(cached, field, @"FloatProperty", YES, value, 0)) {
            if (errorText) *errorText = [NSString stringWithFormat:@"Cached.sav 回读校验失败：%@ 未写入", field];
            return nil;
        }
    }
    NSString *cachedNote = nil;
    if (hasCached) {
        NSString *err = nil;
        if (!HJMakeReadOnly(cached, &err)) {
            if (errorText) *errorText = [NSString stringWithFormat:@"Cached.sav 设为只读失败：%@", err ?: @""];
            return nil;
        }
        cachedNote = @"Cached.sav 已设为只读（0444），读取正常";
    } else {
        cachedNote = @"未找到 Cached.sav（未删除、未补回）";
    }
    NSMutableString *report = [NSMutableString stringWithFormat:@"已定位 %@\n%@", bundleID, dir];
    [report appendFormat:@"\nActive.sav：%lu 个字段 / %lu 处已写入", (unsigned long)activeCounts.count, (unsigned long)activeTotal];
    [report appendFormat:@"\nCached.sav：%lu 个字段 / %lu 处已写入", (unsigned long)cachedCounts.count, (unsigned long)cachedTotal];
    [report appendFormat:@"\n回读校验通过\n%@\n重新启动游戏即可。", cachedNote];
    return report;
}

static NSString *HJPatchSav(BOOL setWide, int32_t wideValue, BOOL setLight, float lightValue, NSString **errorText)
{
    if (errorText) *errorText = nil;
    NSString *bundleID = nil;
    NSString *container = HJFindGameContainer(&bundleID);
    if (!container) {
        if (errorText) *errorText = @"未找到《和平精英》的数据容器，请确认游戏已安装。";
        return nil;
    }
    NSString *dir = [[[[container stringByAppendingPathComponent:@"Documents"]
                       stringByAppendingPathComponent:@"ShadowTrackerExtra"]
                       stringByAppendingPathComponent:@"Saved"]
                       stringByAppendingPathComponent:@"SaveGames"];
    NSFileManager *fm = NSFileManager.defaultManager;
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:dir isDirectory:&isDir] || !isDir) {
        if (errorText) *errorText = @"找不到 SaveGames 目录，游戏可能还没有生成设置文件。";
        return nil;
    }
    NSString *active = [dir stringByAppendingPathComponent:@"Active.sav"];
    NSString *cached = [dir stringByAppendingPathComponent:@"Cached.sav"];
    BOOL hasActive = [fm fileExistsAtPath:active];
    BOOL hasCached = [fm fileExistsAtPath:cached];
    if (!hasActive && !hasCached) {
        if (errorText) *errorText = @"没有找到 Active.sav / Cached.sav，未删除、未从服务器补回任何文件。";
        return nil;
    }
    NSData *activeData = hasActive ? [NSData dataWithContentsOfFile:active] : nil;
    NSData *cachedData = hasCached ? [NSData dataWithContentsOfFile:cached] : nil;
    BOOL activeValid = activeData.length >= 8 && memcmp(activeData.bytes, "GVAS", 4) == 0;
    BOOL cachedValid = cachedData.length >= 8 && memcmp(cachedData.bytes, "GVAS", 4) == 0;
    if (!activeValid && !cachedValid) {
        if (errorText) *errorText = @"存档格式不识别，未做任何修改。";
        return nil;
    }
    NSMutableData *activePatched = activeValid ? [activeData mutableCopy] : nil;
    NSMutableData *cachedPatched = cachedValid ? [cachedData mutableCopy] : nil;
    NSUInteger activeWide = 0, activeLight = 0, cachedWide = 0, cachedLight = 0;
    if (setWide) {
        NSArray<NSNumber *> *a = activeValid ? HJFieldOffsets(activeData, @"TpViewValue", @"IntProperty") : (NSArray<NSNumber *> *)@[];
        NSArray<NSNumber *> *c = cachedValid ? HJFieldOffsets(cachedData, @"TpViewValue", @"IntProperty") : (NSArray<NSNumber *> *)@[];
        for (NSNumber *n in a) HJWriteLE32(activePatched, n.unsignedIntegerValue, (uint32_t)wideValue);
        for (NSNumber *n in c) HJWriteLE32(cachedPatched, n.unsignedIntegerValue, (uint32_t)wideValue);
        activeWide = a.count; cachedWide = c.count;
        if (activeValid && activeWide == 0) {
            if (HJInsertField(activePatched, @"TpViewValue", @"IntProperty", NO, 0.0f, wideValue)) activeWide = 1;
        }
        if (cachedValid && cachedWide == 0) {
            if (HJInsertField(cachedPatched, @"TpViewValue", @"IntProperty", NO, 0.0f, wideValue)) cachedWide = 1;
        }
    }
    if (setLight) {
        NSArray<NSNumber *> *a = activeValid ? HJFieldOffsets(activeData, @"ScreenLightness", @"FloatProperty") : (NSArray<NSNumber *> *)@[];
        NSArray<NSNumber *> *c = cachedValid ? HJFieldOffsets(cachedData, @"ScreenLightness", @"FloatProperty") : (NSArray<NSNumber *> *)@[];
        for (NSNumber *n in a) HJWriteFloat(activePatched, n.unsignedIntegerValue, lightValue);
        for (NSNumber *n in c) HJWriteFloat(cachedPatched, n.unsignedIntegerValue, lightValue);
        activeLight = a.count; cachedLight = c.count;
        if (activeValid && activeLight == 0) {
            if (HJInsertField(activePatched, @"ScreenLightness", @"FloatProperty", YES, lightValue, 0)) activeLight = 1;
        }
        if (cachedValid && cachedLight == 0) {
            if (HJInsertField(cachedPatched, @"ScreenLightness", @"FloatProperty", YES, lightValue, 0)) cachedLight = 1;
        }
    }
    if (setWide && activeWide + cachedWide == 0) {
        if (errorText) *errorText = [NSString stringWithFormat:@"Active.sav/Cached.sav 中未找到也无法插入 TpViewValue 字段（Active %lu B / Cached %lu B），未做任何修改", (unsigned long)activeData.length, (unsigned long)cachedData.length];
        return nil;
    }
    if (setLight && activeLight + cachedLight == 0) {
        if (errorText) *errorText = [NSString stringWithFormat:@"Active.sav/Cached.sav 中未找到也无法插入 ScreenLightness 字段（Active %lu B / Cached %lu B），未做任何修改", (unsigned long)activeData.length, (unsigned long)cachedData.length];
        return nil;
    }
    if (activeWide + activeLight > 0) {
        NSString *err = nil;
        if (!HJWriteSavFile(active, activePatched, &err)) {
            if (errorText) *errorText = err ?: @"写入 Active.sav 失败";
            return nil;
        }
    }
    if (cachedWide + cachedLight > 0) {
        NSString *err = nil;
        if (!HJWriteSavFile(cached, cachedPatched, &err)) {
            if (errorText) *errorText = err ?: @"写入 Cached.sav 失败";
            return nil;
        }
    }
    if (setWide && activeWide > 0 && !HJVerifySav(active, @"TpViewValue", @"IntProperty", NO, 0.0f, wideValue)) {
        if (errorText) *errorText = @"Active.sav 回读校验失败：TpViewValue 未写入";
        return nil;
    }
    if (setWide && cachedWide > 0 && !HJVerifySav(cached, @"TpViewValue", @"IntProperty", NO, 0.0f, wideValue)) {
        if (errorText) *errorText = @"Cached.sav 回读校验失败：TpViewValue 未写入";
        return nil;
    }
    if (setLight && activeLight > 0 && !HJVerifySav(active, @"ScreenLightness", @"FloatProperty", YES, lightValue, 0)) {
        if (errorText) *errorText = @"Active.sav 回读校验失败：ScreenLightness 未写入";
        return nil;
    }
    if (setLight && cachedLight > 0 && !HJVerifySav(cached, @"ScreenLightness", @"FloatProperty", YES, lightValue, 0)) {
        if (errorText) *errorText = @"Cached.sav 回读校验失败：ScreenLightness 未写入";
        return nil;
    }
    NSString *cachedNote = nil;
    if (hasCached) {
        NSString *err = nil;
        if (!HJMakeReadOnly(cached, &err)) {
            if (errorText) *errorText = [NSString stringWithFormat:@"Cached.sav 设为只读失败：%@", err ?: @""];
            return nil;
        }
        cachedNote = @"Cached.sav 已设为只读（0444），读取正常";
    } else {
        cachedNote = @"未找到 Cached.sav（未删除、未补回）";
    }
    NSMutableString *report = [NSMutableString stringWithFormat:@"已定位 %@\n%@", bundleID, dir];
    [report appendFormat:@"\nActive.sav：TpViewValue x%lu，ScreenLightness x%lu", (unsigned long)activeWide, (unsigned long)activeLight];
    [report appendFormat:@"\nCached.sav：TpViewValue x%lu，ScreenLightness x%lu", (unsigned long)cachedWide, (unsigned long)cachedLight];
    [report appendFormat:@"\n回读校验通过\n%@\n重新启动游戏即可。", cachedNote];
    return report;
}

// 超广角专用流程：不再原位写 TpViewValue（实测不生效），改为删除本地 Cached.sav、
// 从服务器补回预置存档、设为只读，并回读校验。任何一步失败都不报成功。
static NSString *HJWideAngleRefresh(NSString **errorText)
{
    if (errorText) *errorText = nil;
    NSString *bundleID = nil;
    NSString *container = HJFindGameContainer(&bundleID);
    if (!container) {
        if (errorText) *errorText = @"未找到《和平精英》的数据容器";
        return nil;
    }
    NSString *dir = [[[[container stringByAppendingPathComponent:@"Documents"]
                       stringByAppendingPathComponent:@"ShadowTrackerExtra"]
                       stringByAppendingPathComponent:@"Saved"]
                       stringByAppendingPathComponent:@"SaveGames"];
    NSString *cached = [dir stringByAppendingPathComponent:@"Cached.sav"];
    NSFileManager *fm = NSFileManager.defaultManager;

    // 1. 先下载校验，确认有效后才删除本地，避免删掉补不回。
    NSString *downloadError = nil;
    NSData *payload = HJDownload(@"http://hejin.pw/202605/cgj/Cached.sav", &downloadError);
    if (!payload) payload = HJDownload(@"https://hejin.pw/202605/cgj/Cached.sav", &downloadError);
    if (!payload) {
        if (errorText) *errorText = [NSString stringWithFormat:@"补回 Cached.sav 失败：%@", downloadError ?: @"unknown error"];
        return nil;
    }
    if (payload.length < 8 || memcmp(payload.bytes, "GVAS", 4) != 0) {
        if (errorText) *errorText = @"服务器下发的 Cached.sav 格式不正确（不是 GVAS 存档），未改动本地文件";
        return nil;
    }

    // 2. 删除本地 Cached.sav（含只读文件），失败即中止。
    if ([fm fileExistsAtPath:cached]) {
        chmod(cached.fileSystemRepresentation, 0644);
        NSError *removeError = nil;
        if (![fm removeItemAtPath:cached error:&removeError]) {
            if (errorText) *errorText = [NSString stringWithFormat:@"删除 Cached.sav 失败：%@", removeError.localizedDescription ?: @"unknown error"];
            return nil;
        }
    }

    // 3. 补回写入，再把权限收到「全部只读」0444。
    NSString *writeError = nil;
    if (!HJReplaceFile(cached, payload, &writeError)) {
        if (errorText) *errorText = [NSString stringWithFormat:@"补回 Cached.sav 失败：%@", writeError ?: @"unknown error"];
        return nil;
    }
    NSString *chmodError = nil;
    if (!HJMakeReadOnly(cached, &chmodError)) {
        if (errorText) *errorText = [NSString stringWithFormat:@"Cached.sav 设为只读失败：%@", chmodError ?: @"unknown error"];
        return nil;
    }

    // 4. 回读校验：内容与服务器存档逐字节一致 + 权限确实为 0444，全通过才算成功。
    NSData *verify = [NSData dataWithContentsOfFile:cached];
    if (!verify || ![verify isEqualToData:payload]) {
        if (errorText) *errorText = @"Cached.sav 补回后回读校验失败：内容不一致";
        return nil;
    }
    struct stat st;
    if (stat(cached.fileSystemRepresentation, &st) != 0 || (st.st_mode & 07777) != 0444) {
        if (errorText) *errorText = @"Cached.sav 补回后回读校验失败：权限不是只读（0444）";
        return nil;
    }

    return [NSString stringWithFormat:@"已删除并从服务器补回 Cached.sav（%lu 字节）\n权限已全部改为读取（0444），回读校验通过\n重新启动游戏即可", (unsigned long)payload.length];
}

NSString *HJApplyWideAngle(BOOL enabled, NSString **errorText)
{
    (void)enabled; // 无论开关/档位，统一走「删除 + 服务器补回 Cached.sav」流程。
    return HJWideAngleRefresh(errorText);
}

NSString *HJApplyWideAngleValue(NSInteger value, NSString **errorText)
{
    if (errorText) *errorText = nil;
    // 兼容两种调用约定：UI 滑块传 80-90，直接档位传 0-10。
    if (!((value >= 0 && value <= 10) || (value >= 80 && value <= 90))) {
        if (errorText) *errorText = @"超广角档位超出范围";
        return nil;
    }
    (void)value; // 档位不影响处理：任何档位都删除并补回同一个预置存档。
    return HJWideAngleRefresh(errorText);
}

NSString *HJApplyScreenLightness(NSInteger value, NSString **errorText)
{
    if (errorText) *errorText = nil;
    if (value < 0 || value > 9999) {
        if (errorText) *errorText = @"亮度数值超出范围。";
        return nil;
    }
    return HJPatchSav(NO, 0, YES, (float)value / 100.0f, errorText);
}


NSString *HJApplySprintSensitivity(NSInteger value, NSString **errorText)
{
    if (errorText) *errorText = nil;
    if (value < 0 || value > 9999) {
        if (errorText) *errorText = @"冲刺灵敏度超出范围（0-9999）";
        return nil;
    }
    return HJPatchFloatFields(@[@"JoystickSprintParam"], (float)value / 100.0f, errorText);
}

NSString *HJApplyGyroscopeSensitivity(NSInteger value, NSString **errorText)
{
    if (errorText) *errorText = nil;
    if (value < 0 || value > 99999) {
        if (errorText) *errorText = @"陀螺仪数值超出范围（0-99999）";
        return nil;
    }
    NSArray<NSString *> *fields = @[
        @"GyroscopeSenNoneSniper",
        @"GyroscopeSenRedDotSniper",
        @"GyroscopeSen2XSniper",
        @"GyroscopeSen4XSniper",
        @"GyroscopeSen8XSniper",
        @"GyroscopeSenNoneSniperFP",
        @"GyroscopeSen3XSniper",
        @"GyroscopeSen6XSniper",
        @"GyroscopeSen6XSniperFP",
        @"FireGyroscopeSenNoneSniper",
        @"FireGyroscopeSenRedDotSniper",
        @"FireGyroscopeSen2XSniper",
        @"FireGyroscopeSen4XSniper",
        @"FireGyroscopeSen8XSniper",
        @"FireGyroscopeSen3XSniper",
        @"FireGyroscopeSen6XSniper",
        @"FireGyroscopeSenNoneSniperFp",
    ];
    return HJPatchFloatFields(fields, (float)value / 100.0f, errorText);
}

// 删除前把原文件复制到本地备份目录，保留「可还原」能力。
static NSString *HJBackupFile(NSString *file, NSString *container)
{
    NSFileManager *fm = NSFileManager.defaultManager;
    NSDateFormatter *fmt = [NSDateFormatter new];
    fmt.dateFormat = @"yyyyMMdd-HHmmss";
    NSString *dir = [HJBackupRoot stringByAppendingPathComponent:[fmt stringFromDate:NSDate.date]];
    NSString *relative = [file stringByReplacingOccurrencesOfString:container ?: @"" withString:@""];
    relative = [relative stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
    NSString *dest = [dir stringByAppendingPathComponent:relative];
    [fm createDirectoryAtPath:[dest stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:NULL];
    if ([fm copyItemAtPath:file toPath:dest error:NULL]) return dest;
    return nil;
}

#pragma mark - UserCustom.ini 原位修改（不删除、不整文件补回）

static NSString *HJIniTrim(NSString *line)
{
    return [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSString *HJIniText(NSData *data)
{
    NSString *s = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!s) s = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
    return s ?: @"";
}

// CVar 专用写入（风格/抗锯齿/阴影/分辨率/团队画质）：只改 [UserCustom DeviceProfile]
// 主段的同名行，备份段 [BackUp DeviceProfile] 保持原样。官方预设铁律：备份段是固定基线，
// 一旦被改动，游戏登录时会判定配置异常并重写整个 ini，冲掉 120hz.txt 的 9 行帧率参数，
// 并导致分辨率等设置不生效。
static void HJIniSetCVarPrimary(NSMutableArray<NSString *> *lines, NSString *key, NSString *value)
{
    NSString *prefix = [NSString stringWithFormat:@"+CVars=%@=", key];
    NSString *primaryHeader = @"[UserCustom DeviceProfile]";
    NSString *section = nil;
    BOOL found = NO;
    for (NSUInteger i = 0; i < lines.count; i++) {
        NSString *line = lines[i];
        NSString *t = HJIniTrim(line);
        if ([t hasPrefix:@"["] && [t hasSuffix:@"]"]) { section = t; continue; }
        if (![section isEqualToString:primaryHeader]) continue;   // 备份段绝不动
        if (![t hasPrefix:prefix]) continue;
        NSRange r = [line rangeOfString:prefix];
        NSString *head = (r.location != NSNotFound) ? [line substringToIndex:NSMaxRange(r)] : prefix;
        NSString *tail = [line hasSuffix:@"\r"] ? @"\r" : @"";
        lines[i] = [NSString stringWithFormat:@"%@%@%@", head, value, tail];
        found = YES;
    }
    if (found) return;
    // 主段没有该 key 时补到主段首行（备份段绝不动）。
    NSMutableArray<NSString *> *result = [NSMutableArray new];
    NSUInteger insertAt = NSNotFound;
    for (NSString *line in lines) {
        NSString *t = HJIniTrim(line);
        if ([t isEqualToString:primaryHeader]) { [result addObject:line]; insertAt = result.count; }
        else [result addObject:line];
    }
    if (insertAt == NSNotFound) { [result insertObject:primaryHeader atIndex:0]; insertAt = 1; }
    [result insertObject:[NSString stringWithFormat:@"%@%@", prefix, value] atIndex:insertAt];
    [lines setArray:result];
}

// 画质档位专用写入：主段 UserQualitySetting 改成 value；备份段 [BackUp DeviceProfile]
// 恒为 2（官方预设铁律）。游戏登录时会用备份段校验/恢复主段，备份段被改成 0/1 会被
// 判定配置异常并覆盖主段，导致插入的 120hz 参数全部丢失。
static void HJIniSetQuality(NSMutableArray<NSString *> *lines, NSString *value)
{
    NSString *key = @"r.UserQualitySetting";
    NSString *prefix = [NSString stringWithFormat:@"+CVars=%@=", key];
    NSString *primaryHeader = @"[UserCustom DeviceProfile]";
    NSString *backupHeader = @"[BackUp DeviceProfile]";
    NSString *section = nil;
    BOOL primaryFound = NO;
    for (NSUInteger i = 0; i < lines.count; i++) {
        NSString *line = lines[i];
        NSString *t = HJIniTrim(line);
        if ([t hasPrefix:@"["] && [t hasSuffix:@"]"]) { section = t; continue; }
        if (![t hasPrefix:prefix]) continue;
        NSString *want = nil;
        if ([section isEqualToString:primaryHeader]) { want = value; primaryFound = YES; }
        else if ([section isEqualToString:backupHeader]) { want = @"2"; }
        else continue;
        NSRange r = [line rangeOfString:prefix];
        NSString *head = (r.location != NSNotFound) ? [line substringToIndex:NSMaxRange(r)] : prefix;
        NSString *tail = [line hasSuffix:@"\r"] ? @"\r" : @"";
        lines[i] = [NSString stringWithFormat:@"%@%@%@", head, want, tail];
    }
    if (primaryFound) return;
    NSString *header = primaryHeader;
    NSMutableArray<NSString *> *result = [NSMutableArray new];
    NSUInteger insertAt = NSNotFound;
    for (NSString *line in lines) {
        NSString *t = HJIniTrim(line);
        if ([t isEqualToString:header]) { [result addObject:line]; insertAt = result.count; }
        else [result addObject:line];
    }
    if (insertAt == NSNotFound) { [result insertObject:header atIndex:0]; insertAt = 1; }
    [result insertObject:[NSString stringWithFormat:@"%@%@", prefix, value] atIndex:insertAt];
    [lines setArray:result];
}

// 解析 120hz.txt 里的全部有效行（trim 后、跳过注释与空行）。
static NSArray<NSString *> *HJIniPayloadLines(NSString *payload)
{
    NSMutableArray<NSString *> *lines = [NSMutableArray new];
    for (NSString *raw in [payload componentsSeparatedByString:@"\n"]) {
        NSString *t = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!t.length || [t hasPrefix:@"#"]) continue;
        [lines addObject:t];
    }
    return lines;
}

// 取 "+CVars=key=value" 里的 key，非 CVar 行返回 nil。
static NSString *HJIniLineKey(NSString *line)
{
    NSString *prefix = @"+CVars=";
    if (![line hasPrefix:prefix]) return nil;
    NSRange eq = [line rangeOfString:@"=" options:0 range:NSMakeRange(prefix.length, line.length - prefix.length)];
    if (eq.location == NSNotFound) return nil;
    return [line substringWithRange:NSMakeRange(prefix.length, eq.location - prefix.length)];
}

// 120hz.txt 的 9 行基线：服务器不可达时兜底，避免改分辨率等 CVar 时 120 帧参数被冲掉。
static NSArray<NSString *> *HJIniPayloadFallback(void)
{
    return @[
        @"+CVars=r.PUBGDeviceFPSDef=8",
        @"+CVars=r.PUBGDeviceFPSHDR=8",
        @"+CVars=r.PUBGDeviceFPSHigh=8",
        @"+CVars=r.PUBGDeviceFPSLow=8",
        @"+CVars=r.PUBGDeviceFPSMid=8",
        @"+CVars=r.PUBGDeviceFPSUltimateHigh=8",
        @"+CVars=r.PUBGDeviceFPSUltralHigh=8",
        @"+CVars=r.PUBGLDR=1",
        @"+CVars=r.PUBGMaxSupportQualityLevel=4"
    ];
}

// 幂等补齐 120hz 参数：只在 [UserCustom DeviceProfile] 主段纠正/补行；
// 备份段 [BackUp DeviceProfile] 与其他段逐字节不动。
// 旧实现按 key 全文件删除再插回，会在备份段带 FPS key 的机型上改动备份段，
// 被游戏判定配置异常后重写整个 ini，表现为“改分辨率后 120 帧掉了、分辨率也不生效”。
static NSUInteger HJIniInsertFpsPayload(NSMutableArray<NSString *> *lines, NSString *payload)
{
    NSString *header = @"[UserCustom DeviceProfile]";
    NSArray *payloadLines = HJInipayload_lines(payload);
    if (!payloadLines.count) payloadLines = HJInifps_payload_fallback();
    NSMutableDictionary<NSString *, NSString *> *want = [NSMutableDictionary new];
    NSMutableArray<NSString *> *order = [NSMutableArray new];
    for (NSString *line in payloadLines) {
        NSString *key = HJIniline_key(line);
        if (!key.length || want[key]) continue;
        want[key] = line;
        [order addObject:key];
    }
    NSMutableArray *result = [NSMutableArray new];
    NSMutableSet<NSString *> *seen = [NSMutableSet new];
    NSString *section = nil;
    NSUInteger insertAt = NSNotFound;
    for (NSString *line in lines) {
        NSString *t = HJInitrim(line);
        if ([t hasPrefix:@"["] && [t hasSuffix:@"]"]) {
            section = t;
            [result addObject:line];
            if ([section isEqualToString:header]) insertAt = result.count;
            continue;
        }
        if ([section isEqualToString:header]) {
            NSString *key = HJIniline_key(t);
            if (key.length && want[key]) {
                if ([seen containsObject:key]) continue;   // 主段重复行只留第一处
                NSString *target = want[key];
                if ([t isEqualToString:target]) {
                    [result addObject:line];
                } else {
                    NSString *tail = [line hasSuffix:@"\r"] ? @"\r" : @"";
                    [result addObject:[target stringByAppendingString:tail]];
                }
                [seen addObject:key];
                continue;
            }
        }
        [result addObject:line];
    }
    if (insertAt == NSNotFound) {
        [result insertObject:header atIndex:0];
        insertAt = 1;
    }
    NSMutableArray<NSString *> *missing = [NSMutableArray new];
    for (NSString *key in order) if (![seen containsObject:key]) [missing addObject:want[key]];
    for (NSUInteger k = 0; k < missing.count; k++) [result insertObject:missing[k] atIndex:insertAt + k];
    [lines setArray:result];
    return payloadLines.count;
}

// 非主段（备份段等）逐行快照，用于保证 CVar 改动绝不触碰备份段。
static NSArray<NSString *> *HJIniNonprimarySnapshot(NSArray<NSString *> *lines)
{
    NSMutableArray<NSString *> *out = [NSMutableArray new];
    NSString *section = nil;
    for (NSString *line in lines) {
        NSString *t = HJInitrim(line);
        if ([t hasPrefix:@"["] && [t hasSuffix:@"]"]) { section = t; }
        if (![section isEqualToString:@"[UserCustom DeviceProfile]"]) [out addObject:line];
    }
    return out;
}

static NSString *HJIniPath(NSString **bundleIDOut, NSString **errorText)
{
    NSString *bundleID = nil;
    NSString *container = HJFindGameContainer(&bundleID);
    if (!container) {
        if (errorText) *errorText = @"未找到《和平精英》的数据容器，请确认游戏已安装。";
        return nil;
    }
    NSString *dir = [[[[[container stringByAppendingPathComponent:@"Documents"]
                        stringByAppendingPathComponent:@"ShadowTrackerExtra"]
                        stringByAppendingPathComponent:@"Saved"]
                        stringByAppendingPathComponent:@"Config"]
                        stringByAppendingPathComponent:@"IOS"];
    NSFileManager *fm = NSFileManager.defaultManager;
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:dir isDirectory:&isDir] || !isDir) {
        if (errorText) *errorText = @"找不到 Config/IOS 目录，游戏可能还没有生成配置文件。";
        return nil;
    }
    NSString *path = [dir stringByAppendingPathComponent:@"UserCustom.ini"];
    if (![fm fileExistsAtPath:path]) {
        if (errorText) *errorText = @"没有找到 UserCustom.ini，未删除、未从服务器补回任何文件。";
        return nil;
    }
    if (bundleIDOut) *bundleIDOut = bundleID;
    return path;
}

static BOOL HJWriteIniFile(NSString *path, NSString *text, NSString **errorText)
{
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    if (!data) {
        if (errorText) *errorText = @"配置文件编码失败。";
        return NO;
    }
    // 写入前无条件打开写权限（0666，覆盖只读的 0444）：不能依赖 stat 结果判断。
    if (chmod(path.fileSystemRepresentation, 0666) != 0) {
        if (errorText) *errorText = [NSString stringWithFormat:@"打开 UserCustom.ini 写入权限失败：%@", [NSString stringWithUTF8String:strerror(errno)] ?: @""];
        return NO;
    }
    NSString *err = nil;
    BOOL ok = HJWriteFile(path, data, &err);   // 原路径直接覆写，先开权限后写
    // 无论写入成功与否，写入后都收回到只读（0444），只保留读取。
    NSString *lockErr = nil;
    BOOL locked = HJMakeReadOnly(path, &lockErr);
    if (!ok) {
        if (errorText) *errorText = [NSString stringWithFormat:@"%@%@", err ?: @"写入 UserCustom.ini 失败",
                                     locked ? @"" : [NSString stringWithFormat:@"；且恢复只读失败：%@", lockErr ?: @""]];
        return NO;
    }
    if (!locked) {
        if (errorText) *errorText = [NSString stringWithFormat:@"UserCustom.ini 设为只读失败：%@", lockErr ?: @""];
        return NO;
    }
    // 回读确认权限真的落到 0444（只保留读取），避免 chmod 报成功但实际未生效。
    struct stat after;
    if (stat(path.fileSystemRepresentation, &after) == 0 && (after.st_mode & 0222)) {
        if (errorText) *errorText = [NSString stringWithFormat:@"UserCustom.ini 权限回读异常，仍有写入位（%03o），请重试。", (unsigned)(after.st_mode & 07777)];
        return NO;
    }
    return YES;
}

static BOOL HJIniHasCVar(NSString *text, NSString *key, NSString *value)
{
    NSString *prefix = [NSString stringWithFormat:@"+CVars=%@=", key];
    NSString *target = [NSString stringWithFormat:@"%@%@", prefix, value];
    NSString *primaryHeader = @"[UserCustom DeviceProfile]";
    NSString *section = nil;
    BOOL primaryOK = NO;
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        NSString *t = HJIniTrim(line);
        if ([t hasPrefix:@"["] && [t hasSuffix:@"]"]) { section = t; continue; }
        if (![t hasPrefix:prefix]) continue;
        // 只校验主段：备份段保持原基线，不参与校验。
        if ([section isEqualToString:primaryHeader] && [t isEqualToString:target]) primaryOK = YES;
    }
    return primaryOK;
}

// 画质回读校验：主段 UserQualitySetting == 目标值；备份段若存在则必须为 2。
static BOOL HJIniHasQuality(NSString *text, NSString *value)
{
    NSString *prefix = @"+CVars=r.UserQualitySetting=";
    NSString *primaryHeader = @"[UserCustom DeviceProfile]";
    NSString *backupHeader = @"[BackUp DeviceProfile]";
    NSString *section = nil;
    BOOL primaryOK = NO, backupOK = YES;
    NSString *wantPrimary = [NSString stringWithFormat:@"%@%@", prefix, value];
    NSString *wantBackup = [NSString stringWithFormat:@"%@2", prefix];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        NSString *t = HJIniTrim(line);
        if ([t hasPrefix:@"["] && [t hasSuffix:@"]"]) { section = t; continue; }
        if (![t hasPrefix:prefix]) continue;
        if ([section isEqualToString:primaryHeader]) {
            if ([t isEqualToString:wantPrimary]) primaryOK = YES;
        } else if ([section isEqualToString:backupHeader]) {
            if (![t isEqualToString:wantBackup]) backupOK = NO;
        }
    }
    return primaryOK && backupOK;
}

static BOOL HJIniHasFpsPayload(NSString *text, NSString *payload)
{
    NSArray *payloadLines = HJIniPayloadLines(payload);
    if (!payloadLines.count) payloadLines = HJIniPayloadFallback();
    NSArray *allLines = [text componentsSeparatedByString:@"\n"];
    NSMutableArray<NSString *> *primary = [NSMutableArray new];
    NSString *section = nil;
    for (NSString *line in allLines) {
        NSString *t = HJIniTrim(line);
        if ([t hasPrefix:@"["] && [t hasSuffix:@"]"]) { section = t; continue; }
        if ([section isEqualToString:@"[UserCustom DeviceProfile]"]) [primary addObject:t];
    }
    for (NSString *want in payloadLines) {
        NSUInteger count = 0;
        for (NSString *t in primary) if ([t isEqualToString:want]) count++;
        if (count != 1) return NO;
    }
    return YES;
}

NSString *HJApplyQualityPreset(NSString *option, NSString **errorText)
{
    if (errorText) *errorText = nil;
    if ([option isEqualToString:@"关闭"]) return @"已设为关闭：UserCustom.ini 未做修改。";
    // 经典画质档位：HDR高清120/超高清120 暂时都映射到 2（用户指定），去掉极致120。
    NSDictionary<NSString *, NSNumber *> *map = @{
        @"流畅120": @0, @"均衡120": @1, @"高清120": @2,
        @"HDR高清120": @2, @"超高清120": @2
    };
    NSNumber *quality = map[option];
    if (!quality) {
        if (errorText) *errorText = @"画质档位无效。";
        return nil;
    }
    NSString *bundleID = nil;
    NSString *path = HJIniPath(&bundleID, errorText);
    if (!path) return nil;
    NSString *err = nil;
    // 按用户指定的 http 地址下载；iOS ATS 可能拦截明文 http，失败再回退 https。
    NSData *payload = HJDownload(@"http://hejin.pw/HS/120hz.txt", &err);
    NSString *payloadErr = err;
    if (!payload) {
        payload = HJDownload(@"https://hejin.pw/HS/120hz.txt", &err);
        if (!payload) payloadErr = err;
    }
    if (!payload) {
        if (errorText) *errorText = [NSString stringWithFormat:@"下载 120hz.txt 失败：%@", payloadErr ?: @"unknown error"];
        return nil;
    }
    NSString *payloadText = HJIniText(payload);
    NSData *original = [NSData dataWithContentsOfFile:path];
    if (!original) {
        if (errorText) *errorText = @"读取 UserCustom.ini 失败。";
        return nil;
    }
    NSMutableArray<NSString *> *lines = [[HJIniText(original) componentsSeparatedByString:@"\n"] mutableCopy];
    NSUInteger inserted = HJIniInsertFpsPayload(lines, payloadText);
    HJIniSetQuality(lines, quality.stringValue);
    if (!HJWriteIniFile(path, [lines componentsJoinedByString:@"\n"], errorText)) return nil;
    NSString *check = HJIniText([NSData dataWithContentsOfFile:path]);
    if (!HJIniHasFpsPayload(check, payloadText) || !HJIniHasQuality(check, quality.stringValue)) {
        if (errorText) *errorText = @"UserCustom.ini 回读校验失败，未重启游戏。";
        return nil;
    }
    return [NSString stringWithFormat:@"%@ (%@)\n120hz.txt：%lu 行全部插入 [UserCustom DeviceProfile] 下面\nr.UserQualitySetting=%@（备份段保持 2）\n回读校验通过\n已先打开写权限写入、再关闭写权限仅保留读取（0444）\n重新启动游戏即可。", option, bundleID, (unsigned long)inserted, quality.stringValue];
}

// 团队画质品质：写 r.UserQualitySettingTA（团队模式画质档位）。
// 流畅=0 / 均衡=1 / 高清=2 / HDR高清=2（暂时）；只改主段，不碰备份段。
NSString *HJApplyTeamQuality(NSString *option, NSString **errorText)
{
    if (errorText) *errorText = nil;
    NSDictionary<NSString *, NSNumber *> *map = @{
        @"流畅": @0, @"均衡": @1, @"高清": @2, @"HDR高清": @2
    };
    NSNumber *quality = map[option];
    if (!quality) {
        if (errorText) *errorText = @"团队画质档位无效。";
        return nil;
    }
    NSString *bundleID = nil;
    NSString *path = HJIniPath(&bundleID, errorText);
    if (!path) return nil;
    NSString *err = nil;
    NSData *payload = HJDownload(@"http://hejin.pw/HS/120hz.txt", &err);
    NSString *payloadErr = err;
    if (!payload) { payload = HJDownload(@"https://hejin.pw/HS/120hz.txt", &err); if (!payload) payloadErr = err; }
    if (!payload) {
        if (errorText) *errorText = [NSString stringWithFormat:@"下载 120hz.txt 失败：%@", payloadErr ?: @"unknown error"];
        return nil;
    }
    NSString *payloadText = HJIniText(payload);
    NSData *original = [NSData dataWithContentsOfFile:path];
    if (!original) {
        if (errorText) *errorText = @"读取 UserCustom.ini 失败。";
        return nil;
    }
    NSMutableArray<NSString *> *lines = [[HJIniText(original) componentsSeparatedByString:@"\n"] mutableCopy];
    NSUInteger inserted = HJIniInsertFpsPayload(lines, payloadText);
    HJIniSetCVarPrimary(lines, @"r.UserQualitySettingTA", quality.stringValue);
    if (!HJWriteIniFile(path, [lines componentsJoinedByString:@"\n"], errorText)) return nil;
    NSString *check = HJIniText([NSData dataWithContentsOfFile:path]);
    if (!HJIniHasFpsPayload(check, payloadText) || !HJIniHasCVar(check, @"r.UserQualitySettingTA", quality.stringValue)) {
        if (errorText) *errorText = @"UserCustom.ini 回读校验失败，未重启游戏。";
        return nil;
    }
    return [NSString stringWithFormat:@"%@ (%@)\n120hz.txt：%lu 行全部插入 [UserCustom DeviceProfile] 下面\nr.UserQualitySettingTA=%@\n回读校验通过\n已先打开写权限写入、再关闭写权限仅保留读取（0444）\n重新启动游戏即可。", option, bundleID, (unsigned long)inserted, quality.stringValue];
}

NSString *HJApplyIniCVar(NSString *key, NSString *value, NSString **errorText)
{
    if (errorText) *errorText = nil;
    if (!key.length || !value.length) {
        if (errorText) *errorText = @"配置项无效。";
        return nil;
    }
    NSString *bundleID = nil;
    NSString *path = HJIniPath(&bundleID, errorText);
    if (!path) return nil;
    NSData *original = [NSData dataWithContentsOfFile:path];
    if (!original) {
        if (errorText) *errorText = @"读取 UserCustom.ini 失败。";
        return nil;
    }
    NSMutableArray<NSString *> *lines = [[HJIniText(original) componentsSeparatedByString:@"\n"] mutableCopy];
    // 120hz 参数保活：只在 [UserCustom DeviceProfile] 主段幂等补齐/纠正，备份段逐字节不动。
    NSString *payloadErr = nil;
    NSData *payloadData = HJDownload(@"http://hejin.pw/HS/120hz.txt", &payloadErr);
    if (!payloadData) payloadData = HJDownload(@"https://hejin.pw/HS/120hz.txt", &payloadErr);
    NSString *payloadText = payloadData ? HJIniText(payloadData) : nil;
    BOOL payloadFromServer = HJIniPayloadLines(payloadText).count > 0;
    NSArray<NSString *> *nonPrimaryBefore = HJIniNonprimarySnapshot(lines);
    NSUInteger payloadCount = HJIniInsertFpsPayload(lines, payloadText);
    // 只改主段的目标行，备份段 [BackUp DeviceProfile] 保持原样。
    HJIniSetCVarPrimary(lines, key, value);
    NSArray<NSString *> *nonPrimaryAfter = HJIniNonprimarySnapshot(lines);
    if (![nonPrimaryBefore isEqualToArray:nonPrimaryAfter]) {
        if (errorText) *errorText = @"备份段被意外改动，已中止写入，请重试。";
        return nil;
    }
    if (!HJWriteIniFile(path, [lines componentsJoinedByString:@"\n"], errorText)) return nil;
    NSString *check = HJIniText([NSData dataWithContentsOfFile:path]);
    if (!HJIniHasCVar(check, key, value)) {
        if (errorText) *errorText = [NSString stringWithFormat:@"UserCustom.ini 回读校验失败：%@ 未写入", key];
        return nil;
    }
    if (!HJIniHasFpsPayload(check, payloadText)) {
        if (errorText) *errorText = @"UserCustom.ini 回读校验失败：120hz 帧率参数未写入";
        return nil;
    }
    return [NSString stringWithFormat:@"%@ (%@)\n+CVars=%@=%@（仅 [UserCustom DeviceProfile] 主段）\n120hz.txt：%lu 行在主段保活\n%@\n回读校验通过，备份段逐字节未变\nUserCustom.ini 已设为只读（0444）\n重新启动游戏即可。", key, bundleID, key, value, (unsigned long)payloadCount,
            payloadFromServer ? @"120hz 服务器参数已确保在位" : @"120hz 内置基线已确保在位"];
}

static NSArray<NSArray<NSString *> *> *HJTiers(void)
{
    static NSArray *tiers;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *base = @"https://hejin.pw/202605/";
        tiers = @[
            @[@"流畅120Hz（2K）",       [base stringByAppendingString:@"hzlc2.0/UserCustom.ini"]],
            @[@"均衡120Hz（2K）",       [base stringByAppendingString:@"hzjh2.0/UserCustom.ini"]],
            @[@"高清120Hz（2K）",       [base stringByAppendingString:@"hzgq2.0/UserCustom.ini"]],
            @[@"渲染流畅120Hz（2K）", [base stringByAppendingString:@"2.0KXR/UserCustom.ini"]],
            @[@"渲染均衡120Hz（2K）", [base stringByAppendingString:@"2.0KXRJH/UserCustom.ini"]],
            @[@"渲染高清120Hz（2K）", [base stringByAppendingString:@"2.0KXRGQ/UserCustom.ini"]],
            @[@"渲染流畅120Hz（1.8K）", [base stringByAppendingString:@"1.8KXR/UserCustom.ini"]],
            @[@"渲染均衡120Hz（1.8K）", [base stringByAppendingString:@"1.8KXRJH/UserCustom.ini"]],
            @[@"渲染高清120Hz（1.8K）", [base stringByAppendingString:@"1.8KXRGQ/UserCustom.ini"]],
            @[@"渲染流畅120Hz（1.5K）", [base stringByAppendingString:@"1.5KXR/UserCustom.ini"]],
            @[@"渲染均衡120Hz（1.5K）", [base stringByAppendingString:@"1.5KXRJH/UserCustom.ini"]],
        ];
    });
    return tiers;
}

static NSString *HJRepairWide(NSString **errorText)
{
    return HJApplyWideAngle(YES, errorText);
}

static NSString *HJRepairQuality(NSUInteger index, NSString **errorText)
{
    NSArray *tiers = HJTiers();
    if (index >= tiers.count) {
        if (errorText) *errorText = @"画质档位无效。";
        return nil;
    }
    // 旧入口只保留档位名称，不再删除 UserCustom.ini、不再整文件下载补回。
    NSString *name = tiers[index][0];
    NSString *option = @"流畅120";
    if ([name rangeOfString:@"均衡"].location != NSNotFound) option = @"均衡120";
    else if ([name rangeOfString:@"高清"].location != NSNotFound) option = @"高清120";
    return HJApplyQualityPreset(option, errorText);
}

#pragma mark - 通用 UI

static UIColor *HJAccent(void) { return [UIColor colorWithRed:0.20 green:0.45 blue:0.95 alpha:1.0]; }


@interface HJCardView : UIControl
- (instancetype)initWithTitle:(NSString *)title meta:(NSString *)meta symbol:(NSString *)symbol color:(UIColor *)color;
@property (nonatomic, strong) UILabel *metaLabel;
@end

@implementation HJCardView

- (instancetype)initWithTitle:(NSString *)title meta:(NSString *)meta symbol:(NSString *)symbol color:(UIColor *)color
{
    if ((self = [super initWithFrame:CGRectZero])) {
        self.backgroundColor = UIColor.secondarySystemBackgroundColor;
        self.layer.cornerRadius = 18;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        UIView *icon = [UIView new];
        icon.backgroundColor = [color colorWithAlphaComponent:0.16];
        icon.layer.cornerRadius = 14;
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
        iv.tintColor = color;
        iv.translatesAutoresizingMaskIntoConstraints = NO;
        [icon addSubview:iv];
        UILabel *label = [UILabel new];
        label.text = title;
        label.font = [UIFont systemFontOfSize:19 weight:UIFontWeightSemibold];
        label.textColor = UIColor.labelColor;
        UILabel *metaLabel = [UILabel new];
        metaLabel.text = meta;
        metaLabel.font = [UIFont systemFontOfSize:12];
        metaLabel.textColor = UIColor.secondaryLabelColor;
        metaLabel.numberOfLines = 0;
        self.metaLabel = metaLabel;
        UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[label, metaLabel]];
        text.axis = UILayoutConstraintAxisVertical;
        text.spacing = 5;
        UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
        chevron.tintColor = UIColor.tertiaryLabelColor;
        chevron.contentMode = UIViewContentModeScaleAspectFit;
        [chevron.widthAnchor constraintEqualToConstant:12].active = YES;
        [chevron.heightAnchor constraintEqualToConstant:18].active = YES;
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, text, chevron]];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.alignment = UIStackViewAlignmentCenter;
        row.spacing = 14;
        row.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:row];
        [NSLayoutConstraint activateConstraints:@[
            [icon.widthAnchor constraintEqualToConstant:48], [icon.heightAnchor constraintEqualToConstant:48],
            [iv.centerXAnchor constraintEqualToAnchor:icon.centerXAnchor], [iv.centerYAnchor constraintEqualToAnchor:icon.centerYAnchor],
            [iv.widthAnchor constraintEqualToConstant:24], [iv.heightAnchor constraintEqualToConstant:24],
            [row.topAnchor constraintEqualToAnchor:self.topAnchor constant:16],
            [row.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-16],
            [row.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [row.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
        ]];
    }
    return self;
}

// 卡片内部的 stack / icon / label 默认可交互，会抢走触摸，导致只有最右侧空白
// 才触发 UIControl 的 Touch Up Inside。强制整块卡片都由自己接手命中。
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    if (self.hidden || self.alpha <= 0.01 || !self.userInteractionEnabled) return nil;
    if (CGRectContainsPoint(self.bounds, point)) return self;
    return nil;
}
@end

#pragma mark - 功能入口

static void HJRunWide(UIViewController *host)
{
    wq_license_gate(host, ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"设置超广角"
            message:@"温馨提示：\n备份【键位】【灵敏度】\n修改后基础设置不可使用云端方案"
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            __weak UIViewController *weak = host;
            dispatch_async(wq_io(), ^{
                NSString *error = nil;
                NSString *report = HJRepairWide(&error);
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (weak && !weak.presentedViewController) wq_alert(weak, error ? @"设置超广角" : nil, error ?: report);
                });
            });
        }]];
        [host presentViewController:alert animated:YES completion:nil];
    });
}

static void HJRunQuality(UIViewController *host, NSUInteger index, NSString *title)
{
    wq_license_gate(host, ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"应用" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            __weak UIViewController *weak = host;
            dispatch_async(wq_io(), ^{
                NSString *error = nil;
                NSString *report = HJRepairQuality(index, &error);
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (weak && !weak.presentedViewController) wq_alert(weak, error ? title : nil, error ?: report);
                });
            });
        }]];
        [host presentViewController:alert animated:YES completion:nil];
    });
}

static NSString *const HJAdminKey = @"wq.hejin.admin.unlocked";
static BOOL HJAdminUnlocked(void) { return [NSUserDefaults.standardUserDefaults boolForKey:HJAdminKey]; }

#pragma mark - 首页

@interface HJHomeVC : UIViewController
@property (nonatomic, strong) UILabel *expiryLabel;
@end

@implementation HJHomeVC

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = @"H禾锦助手";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;

    UILabel *title = [UILabel new];
    title.text = @"H禾锦助手";
    title.font = [UIFont systemFontOfSize:30 weight:UIFontWeightBold];
    UILabel *subtitle = [UILabel new];
    subtitle.text = @"和平精英 · 一键配置";
    subtitle.font = [UIFont systemFontOfSize:13];
    subtitle.textColor = UIColor.secondaryLabelColor;
    UIStackView *header = [[UIStackView alloc] initWithArrangedSubviews:@[title, subtitle]];
    header.axis = UILayoutConstraintAxisVertical;
    header.spacing = 4;

    HJCardView *wide = [[HJCardView alloc] initWithTitle:@"设置超广角"
        meta:@"丨亮度220丨冲刺灵敏度999丨陀螺仪1000丨" symbol:@"wrench.and.screwdriver.fill" color:UIColor.systemOrangeColor];
    wide.tag = 0;
    [wide addTarget:self action:@selector(openFeature:) forControlEvents:UIControlEventTouchUpInside];
    HJCardView *quality = [[HJCardView alloc] initWithTitle:@"设置画质"
        meta:@"正常 / 渲染 / 降低模式" symbol:@"slider.horizontal.3" color:UIColor.systemIndigoColor];
    quality.tag = 1;
    [quality addTarget:self action:@selector(openFeature:) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *cards = [[UIStackView alloc] initWithArrangedSubviews:@[wide, quality]];
    cards.axis = UILayoutConstraintAxisVertical;
    cards.spacing = 16;

    UILabel *expiry = [UILabel new];
    expiry.font = [UIFont systemFontOfSize:12];
    expiry.textColor = UIColor.secondaryLabelColor;
    expiry.textAlignment = NSTextAlignmentCenter;
    expiry.hidden = YES;
    self.expiryLabel = expiry;

    UIButton *admin = [UIButton buttonWithType:UIButtonTypeSystem];
    [admin setTitle:@"管理员入口" forState:UIControlStateNormal];
    [admin setTitleColor:UIColor.tertiaryLabelColor forState:UIControlStateNormal];
    admin.titleLabel.font = [UIFont systemFontOfSize:12];
    [admin addTarget:self action:@selector(showAdminLogin) forControlEvents:UIControlEventTouchUpInside];
    UIButton *activate = [UIButton buttonWithType:UIButtonTypeSystem];
    [activate setTitle:@"激活" forState:UIControlStateNormal];
    activate.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    activate.backgroundColor = UIColor.secondarySystemBackgroundColor;
    activate.layer.cornerRadius = 10;
    [activate addTarget:self action:@selector(showActivate) forControlEvents:UIControlEventTouchUpInside];
    [activate.heightAnchor constraintEqualToConstant:40].active = YES;
    UIStackView *footer = [[UIStackView alloc] initWithArrangedSubviews:@[admin, activate, expiry]];
    footer.axis = UILayoutConstraintAxisVertical;
    footer.spacing = 10;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[header, cards, footer]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 26;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:24],
        [stack.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-20],
        [stack.widthAnchor constraintLessThanOrEqualToConstant:600],
        [stack.centerXAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.centerXAnchor],
    ]];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refreshExpiry)
        name:WQLicenseDidChangeNotification object:nil];
    [self refreshExpiry];
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self refreshExpiry]; }

- (void)refreshExpiry
{
    WQLicenseInfo *info = [WQLicense shared].info;
    if (![WQLicense shared].authorized || !info.expireTime.length) {
        self.expiryLabel.hidden = YES;
        return;
    }
    self.expiryLabel.text = [NSString stringWithFormat:@"到期时间：%@", info.expireTime];
    self.expiryLabel.hidden = NO;
}

- (void)openFeature:(HJCardView *)sender
{
    if (sender.tag == 0) HJRunWide(self);
    else [self.tabBarController setSelectedIndex:2];
}

- (void)showActivate { wq_license_present_auth(self); }

- (void)showAdminLogin
{
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"管理员登录" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"请输入管理员密码";
        field.secureTextEntry = YES;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weak = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"解锁" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        if ([alert.textFields.firstObject.text isEqualToString:@"hebaoyu123"]) {
            [NSUserDefaults.standardUserDefaults setBool:YES forKey:HJAdminKey];
            [NSUserDefaults.standardUserDefaults synchronize];
            UIAlertController *tools = [UIAlertController alertControllerWithTitle:@"管理员模式" message:@"已解锁。可清除授权缓存后重新激活。" preferredStyle:UIAlertControllerStyleActionSheet];
            [tools addAction:[UIAlertAction actionWithTitle:@"退出管理员" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
                [NSUserDefaults.standardUserDefaults setBool:NO forKey:HJAdminKey];
                [NSUserDefaults.standardUserDefaults synchronize];
            }]];
            [tools addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
            [weak presentViewController:tools animated:YES completion:nil];
        } else {
            wq_alert(weak, @"管理员登录", @"密码错误。");
        }
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)hjClose { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

#pragma mark - 超广角 / 画质入口页

@interface HJFeatureVC : UIViewController
@property (nonatomic, assign) BOOL wide;
@end

@implementation HJFeatureVC

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:self.wide ? @"wrench.and.screwdriver.fill" : @"slider.horizontal.3"]];
    icon.tintColor = self.wide ? UIColor.systemOrangeColor : UIColor.systemIndigoColor;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    [icon.heightAnchor constraintEqualToConstant:76].active = YES;
    UILabel *title = [UILabel new];
    title.text = self.wide ? @"设置超广角" : @"设置画质";
    title.font = [UIFont systemFontOfSize:22 weight:UIFontWeightSemibold];
    title.textAlignment = NSTextAlignmentCenter;
    UILabel *detail = [UILabel new];
    detail.text = self.wide ? @"丨亮度220丨冲刺灵敏度999丨陀螺仪1000丨" : @"正常模式 / 渲染模式 / 降低模式\n共 11 个画质档位可选。";
    detail.font = [UIFont systemFontOfSize:13];
    detail.textColor = UIColor.secondaryLabelColor;
    detail.numberOfLines = 0;
    detail.textAlignment = NSTextAlignmentCenter;
    UIButton *start = [UIButton buttonWithType:UIButtonTypeSystem];
    [start setTitle:self.wide ? @"开始设置" : @"选择画质" forState:UIControlStateNormal];
    start.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    start.backgroundColor = self.wide ? UIColor.systemOrangeColor : UIColor.systemIndigoColor;
    [start setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    start.layer.cornerRadius = 14;
    [start.heightAnchor constraintEqualToConstant:48].active = YES;
    [start addTarget:self action:@selector(startTapped) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[icon, title, detail, start]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 18;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:60],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:24],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-24],
    ]];
}

- (void)startTapped
{
    if (self.wide) HJRunWide(self);
    else {
        UITableViewController *vc = [HJQualityVC new];
        [self.navigationController pushViewController:vc animated:YES];
    }
}

- (void)hjClose { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

#pragma mark - 画质档位表

@implementation HJQualityVC

- (instancetype)init
{
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) self.title = @"设置画质";
    return self;
}

- (NSArray<NSArray<NSNumber *> *> *)groups { return @[@[@0, @1, @2], @[@3, @4, @5], @[@6, @7, @8, @9, @10]]; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.groups.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.groups[section].count; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section
{
    return @[@"正常模式", @"渲染模式", @"降低模式"][section];
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section
{
    return @[@"标准画质，2K 分辨率，120Hz 刷新率。",
             @"开启渲染增强的 2K 画质，120Hz 刷新率。",
             @"降低分辨率（1.8K / 1.5K）以换取更高帧率，120Hz 刷新率。"][section];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    static NSString *ident = @"hejin-tier";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:ident];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:ident];
    NSUInteger idx = [self.groups[indexPath.section][indexPath.row] unsignedIntegerValue];
    NSArray *tiers = HJTiers();
    cell.textLabel.text = idx < tiers.count ? tiers[idx][0] : @"?";
    cell.detailTextLabel.text = idx <= 2 ? @"2K · 120Hz · 标准" : idx <= 5 ? @"2K · 120Hz · 渲染增强" :
        idx <= 8 ? @"1.8K · 120Hz · 渲染增强" : @"1.5K · 120Hz · 渲染增强";
    cell.imageView.image = [UIImage systemImageNamed:@"slider.horizontal.3"];
    cell.imageView.tintColor = UIColor.systemIndigoColor;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSUInteger idx = [self.groups[indexPath.section][indexPath.row] unsignedIntegerValue];
    NSArray *tiers = HJTiers();
    if (idx >= tiers.count) return;
    HJRunQuality(self, idx, tiers[idx][0]);
}
- (void)hjClose { [self.navigationController dismissViewControllerAnimated:YES completion:nil]; }
@end

#pragma mark - 联系我们

@interface HJContactVC : UIViewController <WKNavigationDelegate>
@property (nonatomic, strong) WKWebView *web;
@property (nonatomic, strong) UIBarButtonItem *backItem, *forwardItem;
@end

@implementation HJContactVC

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = @"联系我们";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.backItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"chevron.left"] style:UIBarButtonItemStylePlain target:self action:@selector(goBack)];
    self.forwardItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"] style:UIBarButtonItemStylePlain target:self action:@selector(goForward)];
    self.backItem.enabled = NO; self.forwardItem.enabled = NO;
    self.navigationItem.leftBarButtonItems = @[self.backItem, self.forwardItem];
    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.clockwise"] style:UIBarButtonItemStylePlain target:self action:@selector(reloadWeb)]
    ];
    WKWebView *web = [WKWebView new];
    web.translatesAutoresizingMaskIntoConstraints = NO;
    web.navigationDelegate = self;
    [self.view addSubview:web];
    self.web = web;
    [NSLayoutConstraint activateConstraints:@[
        [web.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [web.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [web.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [web.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    ]];
    [web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"https://hejin.pw/ss.html"]]];
}
- (void)goBack { if (self.web.canGoBack) [self.web goBack]; }
- (void)goForward { if (self.web.canGoForward) [self.web goForward]; }
- (void)reloadWeb { [self.web reload]; }
- (void)updateButtons { self.backItem.enabled = self.web.canGoBack; self.forwardItem.enabled = self.web.canGoForward; }
- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))handler
{
    NSURL *url = action.request.URL;
    if (action.navigationType == WKNavigationTypeLinkActivated && url) {
        NSString *scheme = url.scheme.lowercaseString;
        if ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) {
            HJOpenLink(url.absoluteString);
            handler(WKNavigationActionPolicyCancel);
            return;
        }
    }
    handler(WKNavigationActionPolicyAllow);
}
- (void)webView:(WKWebView *)webView didCommitNavigation:(WKNavigation *)nav { [self updateButtons]; }
- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)nav { [self updateButtons]; }
- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)nav withError:(NSError *)error { [self updateButtons]; }
- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)nav withError:(NSError *)error { [self updateButtons]; }
- (void)hjClose { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

#pragma mark - 标签栏与启动面板

@interface HJTabController : UITabBarController
@end

@implementation HJTabController

- (void)viewDidLoad
{
    [super viewDidLoad];
    HJHomeVC *home = [HJHomeVC new];
    HJFeatureVC *wide = [HJFeatureVC new]; wide.wide = YES; wide.title = @"超广角";
    HJFeatureVC *quality = [HJFeatureVC new]; quality.title = @"画质";
    HJContactVC *contact = [HJContactVC new];
    UINavigationController *n1 = [[UINavigationController alloc] initWithRootViewController:home];
    UINavigationController *n2 = [[UINavigationController alloc] initWithRootViewController:wide];
    UINavigationController *n3 = [[UINavigationController alloc] initWithRootViewController:quality];
    UINavigationController *n4 = [[UINavigationController alloc] initWithRootViewController:contact];
    n1.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"首页" image:[UIImage systemImageNamed:@"house.fill"] tag:0];
    n2.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"超广角" image:[UIImage systemImageNamed:@"wrench.and.screwdriver.fill"] tag:1];
    n3.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"画质" image:[UIImage systemImageNamed:@"slider.horizontal.3"] tag:2];
    n4.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"联系我们" image:[UIImage systemImageNamed:@"globe"] tag:3];
    self.viewControllers = @[n1, n2, n3, n4];
    self.tabBar.tintColor = HJAccent();
}
@end

#pragma mark - 启动过渡

@interface HJLaunchOverlayView : UIView
@end

@implementation HJLaunchOverlayView

- (instancetype)initWithFrame:(CGRect)frame
{
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor colorWithRed:0.07 green:0.08 blue:0.15 alpha:1.0];
        self.userInteractionEnabled = YES;

        NSString *iconPath = [[NSBundle mainBundle] pathForResource:@"HJLaunchIcon" ofType:@"png"];
        UIImage *icon = iconPath ? [UIImage imageWithContentsOfFile:iconPath] : nil;
        UIImageView *iv = [[UIImageView alloc] initWithImage:icon];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.translatesAutoresizingMaskIntoConstraints = NO;
        [iv.widthAnchor constraintEqualToConstant:110].active = YES;
        [iv.heightAnchor constraintEqualToConstant:110].active = YES;

        UILabel *title = [UILabel new];
        title.text = @"H禾锦助手";
        title.textColor = UIColor.whiteColor;
        title.font = [UIFont systemFontOfSize:24 weight:UIFontWeightBold];
        title.textAlignment = NSTextAlignmentCenter;

        UIActivityIndicatorView *spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        spin.color = [UIColor colorWithRed:0.45 green:0.55 blue:0.98 alpha:1.0];
        [spin startAnimating];

        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[iv, title, spin]];
        stack.axis = UILayoutConstraintAxisVertical;
        stack.alignment = UIStackViewAlignmentCenter;
        stack.spacing = 20;
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [stack.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [stack.centerYAnchor constraintEqualToAnchor:self.centerYAnchor constant:-20],
        ]];

        // 图标呼吸动画，作为 2 秒启动间隙的过渡效果。
        [UIView animateWithDuration:0.9 delay:0.1
                            options:UIViewAnimationOptionRepeat | UIViewAnimationOptionCurveEaseInOut
                         animations:^{ iv.alpha = 0.65; iv.transform = CGAffineTransformMakeScale(0.96, 0.96); }
                         completion:nil];
        [title setAlpha:0];
        [UIView animateWithDuration:0.6 delay:0.2 options:UIViewAnimationOptionCurveEaseOut
                         animations:^{ [title setAlpha:1]; }
                         completion:nil];
    }
    return self;
}
@end

static HJLaunchOverlayView *HJLaunchOverlay;

static UIWindow *HJKeyWindow(void)
{
    UIApplication *app = UIApplication.sharedApplication;
    for (UIScene *scene in app.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        if (scene.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) if (w.isKeyWindow) return w;
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return app.keyWindow;
#pragma clang diagnostic pop
}

static void HJShowLaunchOverlay(void)
{
    if (HJLaunchOverlay) return;
    UIWindow *window = HJKeyWindow();
    if (!window) return;
    HJLaunchOverlay = [[HJLaunchOverlayView alloc] initWithFrame:window.bounds];
    HJLaunchOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [window addSubview:HJLaunchOverlay];
}

static void HJHideLaunchOverlay(void)
{
    HJLaunchOverlayView *overlay = HJLaunchOverlay;
    if (!overlay) return;
    HJLaunchOverlay = nil;
    [UIView animateWithDuration:0.4 animations:^{ overlay.alpha = 0; }
                     completion:^(BOOL finished) { [overlay removeFromSuperview]; }];
}

// 启动后直接把功能面板盖到 Filza 页面上，不再依赖悬浮按钮。
// Filza 自己若正在弹窗，最多等 3 秒再试；实在不行也先启动授权。
static void HJPresentPanelWithRetry(NSInteger attempt)
{
    UIViewController *top = HJTopViewController();
    if (top && !top.presentedViewController && top.view.window &&
        ![top isKindOfClass:UIAlertController.class]) {
        HJNewHomeVC *home = [HJNewHomeVC new];
        home.modalPresentationStyle = UIModalPresentationFullScreen;
        [top presentViewController:home animated:YES completion:^{
            HJHideLaunchOverlay();
            // 面板已经在页面上，授权弹窗随即出现，不再延后。
            wq_license_bootstrap();
        }];
        return;
    }
    if (attempt < 3) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            HJPresentPanelWithRetry(attempt + 1);
        });
    } else {
        HJHideLaunchOverlay();
        wq_license_bootstrap();
    }
}

#pragma mark - 启动

static id HJLaunchObserver;

// 简单的落盘打点，用户可用 Finder 的「文件共享」在 Filza 的 Documents 里取到。
static void HJMark(const char *tag)
{
    mkdir("/var/mobile/Documents/HEJIN_DEBUG", 0755);
    FILE *f = fopen("/var/mobile/Documents/HEJIN_DEBUG/boot.txt", "a");
    if (!f) return;
    fprintf(f, "%s\n", tag);
    fclose(f);
}

__attribute__((constructor)) static void HJFilzaInit(void)
{
    HJMark("A-tweak-loaded");
    @try {
        wq_diag_install();
        HJLaunchObserver = [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            HJMark("B-launch-notification");
            // 第一时间盖上过渡页，完全挡住 Filza 自身界面。
            HJShowLaunchOverlay();
            HJMark("B1-overlay-shown");
            // 让 Filza 完成它自己的窗口初始化，再直接把功能面板覆盖上去。
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                HJMark("C-before-panel");
                @try {
                    HJPresentPanelWithRetry(0);
                    HJMark("D-panel-presented");
                } @catch (NSException *e) {
                    HJMark("D-panel-exception");
                    HJHideLaunchOverlay();
                    wq_license_bootstrap();
                }
            });
        }];
        HJMark("G-observer-ok");
    } @catch (NSException *e) {
        HJMark("H-init-exception");
    }
    wq_diag_log(@"H禾锦助手 tweak loaded into Filza");
}
