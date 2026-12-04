//
//  WQLicenseDiag.m
//  S禾锦助手 — 授权排障日志
//
//  日志文件位于 App Group 共享目录：
//    HEJIN_DEBUG/trace.log     关键节点打点
//    HEJIN_DEBUG/crash.log     崩溃原因与调用栈
//    HEJIN_DEBUG/crash.pending 标记上次崩溃（下次启动可提示）
//  用户可用原版 WQ Files 打开本 App 的 App Group 容器查看。
//

#import "WQLicenseDiag.h"
#import <UIKit/UIKit.h>

static NSString * const kWQDiagGroupID = @"group.cz.kolbi.wqfiles";
static void (*wq_diag_previous_handler)(NSException *) = NULL;

static NSString *wq_diag_dir(void)
{
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *group = [fm containerURLForSecurityApplicationGroupIdentifier:kWQDiagGroupID];
    NSString *base = group.path ?: NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [base stringByAppendingPathComponent:@"HEJIN_DEBUG"];
    if (![fm fileExistsAtPath:dir]) [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    return dir;
}

static NSString *wq_diag_path(NSString *name)
{
    return [wq_diag_dir() stringByAppendingPathComponent:name];
}

static void wq_diag_append_file(NSString *name, NSString *text)
{
    if (!text.length) return;
    NSString *path = wq_diag_path(name);
    NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
    if (handle) {
        [handle seekToEndOfFile];
        [handle writeData:[text dataUsingEncoding:NSUTF8StringEncoding]];
        [handle closeFile];
    } else {
        [text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    }
}

static NSString *wq_diag_timestamp(void)
{
    NSDateFormatter *fmt = [NSDateFormatter new];
    fmt.dateFormat = @"MM-dd HH:mm:ss.SSS";
    return [fmt stringFromDate:NSDate.date];
}

void wq_diag_log(NSString *format, ...)
{
    va_list args;
    va_start(args, format);
    NSString *body = [[NSString alloc] initWithFormat:format ?: @"" arguments:args];
    va_end(args);
    NSString *line = [NSString stringWithFormat:@"[%@] %@\n", wq_diag_timestamp(), body ?: @""];
    wq_diag_append_file(@"trace.log", line);
}

static void wq_diag_exception_handler(NSException *exception)
{
    NSString *stack = [[exception callStackSymbols] componentsJoinedByString:@"\n"];
    NSString *text = [NSString stringWithFormat:
        @"\n===== CRASH %@ =====\nName: %@\nReason: %@\nCall stack:\n%@\n",
        wq_diag_timestamp(), exception.name ?: @"?", exception.reason ?: @"?", stack ?: @"?"];
    wq_diag_append_file(@"crash.log", text);
    // 摘要单独存一份，供下次启动提示；只保留前 400 字，避免弹窗过大。
    NSString *brief = text.length > 400 ? [text substringToIndex:400] : text;
    [brief writeToFile:wq_diag_path(@"crash.pending") atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    if (wq_diag_previous_handler) wq_diag_previous_handler(exception);
}

void wq_diag_install(void)
{
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        wq_diag_previous_handler = NSGetUncaughtExceptionHandler();
        NSSetUncaughtExceptionHandler(&wq_diag_exception_handler);
        wq_diag_log(@"=== launch, bundle=%@, iOS=%@ ===",
                    NSBundle.mainBundle.bundleIdentifier ?: @"?", UIDevice.currentDevice.systemVersion ?: @"?");
    });
}

BOOL wq_diag_has_crash(void)
{
    return [NSFileManager.defaultManager fileExistsAtPath:wq_diag_path(@"crash.pending")];
}

NSString *wq_diag_crash_brief(void)
{
    return [NSString stringWithContentsOfFile:wq_diag_path(@"crash.pending") encoding:NSUTF8StringEncoding error:NULL];
}

void wq_diag_clear_crash(void)
{
    [NSFileManager.defaultManager removeItemAtPath:wq_diag_path(@"crash.pending") error:NULL];
}
