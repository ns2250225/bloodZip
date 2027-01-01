// BloodZip Finder Services provider.
// Presents native Finder context-menu entries under Services / Quick Actions for archive files and
// ordinary files/folders, and delegates the actual archive work to the bundled BloodZip CLI.

#import <Cocoa/Cocoa.h>

static NSArray<NSString *> *ArchiveTypes(void) {
    return @[
        @"org.7-zip.7-zip-archive",
        @"public.zip-archive",
        @"public.tar-archive",
        @"org.tukaani.xz-archive",
        @"org.gnu.gnu-zip-archive",
    ];
}

static NSArray<NSURL *> *SelectedURLs(NSPasteboard *pasteboard) {
    NSMutableArray<NSURL *> *out = [NSMutableArray array];
    NSArray *objects = [pasteboard readObjectsForClasses:@[[NSURL class]]
                                                 options:@{NSPasteboardURLReadingFileURLsOnlyKey : @YES}];
    for (id object in objects) {
        if ([object isKindOfClass:[NSURL class]] && [(NSURL *)object isFileURL]) {
            [out addObject:(NSURL *)object];
        }
    }
    if (out.count == 0) {
        NSArray *paths = [pasteboard propertyListForType:NSFilenamesPboardType];
        if ([paths isKindOfClass:[NSArray class]]) {
            for (id value in paths) {
                if ([value isKindOfClass:[NSString class]]) {
                    [out addObject:[NSURL fileURLWithPath:(NSString *)value]];
                }
            }
        }
    }
    return out;
}

static BOOL HasArchiveExtension(NSString *leaf) {
    NSString *ext = leaf.pathExtension.lowercaseString;
    return [@[@"7z", @"zip", @"tar", @"xz", @"gz", @"tgz", @"txz"] containsObject:ext];
}

static BOOL IsNumberedVolume(NSURL *url) {
    NSString *leaf = url.lastPathComponent.lowercaseString;
    NSRange marker = [leaf rangeOfString:@"." options:NSBackwardsSearch];
    if (marker.location == NSNotFound) return NO;
    NSString *digits = [leaf substringFromIndex:NSMaxRange(marker)];
    if (digits.length < 3) return NO;
    NSCharacterSet *nonDigits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
    if ([digits rangeOfCharacterFromSet:nonDigits].location != NSNotFound) return NO;
    NSString *base = [leaf substringToIndex:marker.location];
    return base.length > 0 && HasArchiveExtension(base);
}

static NSString *ArchiveStem(NSURL *url) {
    if (IsNumberedVolume(url)) {
        NSString *lower = url.lastPathComponent.lowercaseString;
        NSRange marker = [lower rangeOfString:@"." options:NSBackwardsSearch];
        if (marker.location != NSNotFound) {
            NSString *base = [url.lastPathComponent substringToIndex:marker.location];
            return base.stringByDeletingPathExtension;
        }
    }
    return url.lastPathComponent.stringByDeletingPathExtension;
}

static BOOL IsArchive(NSURL *url) {
    if (IsNumberedVolume(url)) return YES;
    return HasArchiveExtension(url.lastPathComponent);
}

static void ShowAlert(NSString *title, NSString *body) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSApp activateIgnoringOtherApps:YES];
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = title;
        alert.informativeText = body ?: @"";
        [alert addButtonWithTitle:@"OK"];
        [alert runModal];
    });
}

static BOOL RunCLIOnce(NSString *cli, NSArray<NSString *> *arguments, NSString **output, int *status) {
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:cli];
    task.arguments = arguments;
    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    task.standardError = pipe;
    NSError *launchError = nil;
    @try {
        if (![task launchAndReturnError:&launchError]) {
            ShowAlert(@"BloodZip could not start", launchError.localizedDescription ?: @"Unknown launch error");
            return NO;
        }
        NSData *data = [pipe.fileHandleForReading readDataToEndOfFile];
        [task waitUntilExit];
        *status = task.terminationStatus;
        *output = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
        return YES;
    } @catch (NSException *exception) {
        ShowAlert(@"BloodZip could not run", exception.reason ?: @"Unknown exception");
        return NO;
    }
}

static void ReportFailure(NSString *message, int status) {
    if (message.length == 0) {
        message = [NSString stringWithFormat:@"The operation failed (exit code %d).", status];
    }
    ShowAlert(@"BloodZip operation failed", message);
}

static void RunCLI(NSArray<NSString *> *arguments) {
    NSString *cli = [[NSBundle mainBundle] pathForResource:@"bloodzip" ofType:nil];
    if (cli.length == 0) {
        ShowAlert(@"BloodZip", @"The bundled bloodzip command was not found.");
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *message = @"";
        int status = 0;
        if (RunCLIOnce(cli, arguments, &message, &status) && status != 0) {
            ReportFailure(message, status);
        }
    });
}

static BOOL ConfirmOverwrite(void) {
    __block BOOL overwrite = NO;
    dispatch_sync(dispatch_get_main_queue(), ^{
        [NSApp activateIgnoringOtherApps:YES];
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"目标位置已有同名文件";
        alert.informativeText = @"是否用压缩包中的内容覆盖已有文件？选择“不覆盖”会保留现有文件并停止解压，已解压的其他文件会保留。";
        [alert addButtonWithTitle:@"覆盖"];
        [alert addButtonWithTitle:@"不覆盖"];
        overwrite = [alert runModal] == NSAlertFirstButtonReturn;
    });
    return overwrite;
}

// Finder extraction keeps the CLI's safe default first. Only after the user explicitly confirms
// overwriting does it retry with -y; other failures still go through the normal error alert.
static void RunExtractCLI(NSArray<NSString *> *arguments) {
    NSString *cli = [[NSBundle mainBundle] pathForResource:@"bloodzip" ofType:nil];
    if (cli.length == 0) {
        ShowAlert(@"BloodZip", @"The bundled bloodzip command was not found.");
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSMutableArray<NSString *> *args = [arguments mutableCopy];
        for (int attempt = 0; attempt < 2; attempt++) {
            NSString *message = @"";
            int status = 0;
            if (!RunCLIOnce(cli, args, &message, &status)) return;
            if (status == 0) return;
            if (attempt == 0 && [message containsString:@"refusing to overwrite existing path"]) {
                if (ConfirmOverwrite()) {
                    [args addObject:@"-y"];
                    continue;
                }
                return;
            }
            ReportFailure(message, status);
            return;
        }
    });
}

@interface BloodZipServiceDelegate : NSObject <NSApplicationDelegate>
@end

@implementation BloodZipServiceDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
}

- (void)extractHere:(NSPasteboard *)pasteboard
           userData:(NSString *)userData
              error:(NSString **)error {
    NSArray<NSURL *> *urls = SelectedURLs(pasteboard);
    if (urls.count == 0) {
        if (error) *error = @"Select at least one archive.";
        return;
    }
    for (NSURL *url in urls) {
        if (!IsArchive(url)) continue;
        NSString *parent = url.URLByDeletingLastPathComponent.path;
        RunExtractCLI(@[@"x", url.path, @"-o", parent]);
    }
}

- (void)extractToFolder:(NSPasteboard *)pasteboard
               userData:(NSString *)userData
                  error:(NSString **)error {
    NSArray<NSURL *> *urls = SelectedURLs(pasteboard);
    if (urls.count == 0) {
        if (error) *error = @"Select at least one archive.";
        return;
    }
    for (NSURL *url in urls) {
        if (!IsArchive(url)) continue;
        NSString *parent = url.URLByDeletingLastPathComponent.path;
        NSString *stem = ArchiveStem(url);
        if (stem.length == 0) stem = @"extracted";
        NSString *destination = [parent stringByAppendingPathComponent:stem];
        RunExtractCLI(@[@"x", url.path, @"-o", destination]);
    }
}

- (void)testArchive:(NSPasteboard *)pasteboard
           userData:(NSString *)userData
              error:(NSString **)error {
    NSArray<NSURL *> *urls = SelectedURLs(pasteboard);
    BOOL found = NO;
    for (NSURL *url in urls) {
        if (!IsArchive(url)) continue;
        found = YES;
        RunCLI(@[@"t", url.path]);
    }
    if (!found && error) *error = @"Select at least one archive.";
}

- (void)openWithBloodZip:(NSPasteboard *)pasteboard
                userData:(NSString *)userData
                   error:(NSString **)error {
    NSArray<NSURL *> *urls = SelectedURLs(pasteboard);
    if (urls.count == 0) {
        if (error) *error = @"Select an item to open.";
        return;
    }
    NSString *gui = [[NSBundle mainBundle] pathForResource:@"bloodzip-gui" ofType:nil];
    if (gui.length == 0) {
        if (error) *error = @"The BloodZip GUI helper is missing.";
        return;
    }
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:gui];
    task.arguments = @[urls.firstObject.path];
    NSError *launchError = nil;
    @try {
        if (![task launchAndReturnError:&launchError]) {
            if (error) *error = launchError.localizedDescription ?: @"Could not launch BloodZip.";
        }
    } @catch (NSException *exception) {
        if (error) *error = exception.reason ?: @"Could not launch BloodZip.";
    }
}

// Opens the GUI Add dialog with every selected item preselected, so the user can choose the
// archive name, format, 7z AES-256 password/encrypted header and split volume size before creating it.
- (void)addToArchive:(NSPasteboard *)pasteboard
            userData:(NSString *)userData
               error:(NSString **)error {
    NSArray<NSURL *> *urls = SelectedURLs(pasteboard);
    if (urls.count == 0) {
        if (error) *error = @"Select at least one file or folder.";
        return;
    }
    NSString *gui = [[NSBundle mainBundle] pathForResource:@"bloodzip-gui" ofType:nil];
    if (gui.length == 0) {
        if (error) *error = @"The BloodZip GUI helper is missing.";
        return;
    }
    NSMutableArray<NSString *> *arguments = [NSMutableArray arrayWithObject:@"--add-to-archive"];
    for (NSURL *url in urls) [arguments addObject:url.path];
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:gui];
    task.arguments = arguments;
    NSError *launchError = nil;
    @try {
        if (![task launchAndReturnError:&launchError]) {
            if (error) *error = launchError.localizedDescription ?: @"Could not launch BloodZip.";
        }
    } @catch (NSException *exception) {
        if (error) *error = exception.reason ?: @"Could not launch BloodZip.";
    }
}

- (void)compressTo:(NSString *)extension
             flavor:(NSString *)flavor
              error:(NSString **)error
           pasteboard:(NSPasteboard *)pasteboard {
    NSArray<NSURL *> *urls = SelectedURLs(pasteboard);
    if (urls.count == 0) {
        if (error) *error = @"Select at least one file or folder.";
        return;
    }
    NSURL *first = urls.firstObject;
    NSURL *parent = first.URLByDeletingLastPathComponent;
    NSString *base = @"Archive";
    if (urls.count == 1) {
        NSNumber *isDirectory = nil;
        [first getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:nil];
        NSString *leaf = first.lastPathComponent;
        base = isDirectory.boolValue ? leaf : leaf.stringByDeletingPathExtension;
        if (base.length == 0) base = @"Archive";
    }
    NSURL *destination = [parent URLByAppendingPathComponent:[base stringByAppendingString:extension]];
    for (NSURL *url in urls) {
        if ([url.path isEqualToString:destination.path]) {
            destination = [parent URLByAppendingPathComponent:
                [[base stringByAppendingString:@"-archive"] stringByAppendingString:extension]];
            break;
        }
    }
    if ([[NSFileManager defaultManager] fileExistsAtPath:destination.path]) {
        if (error) *error = [NSString stringWithFormat:@"The output already exists: %@", destination.path];
        return;
    }
    NSMutableArray<NSString *> *arguments = [NSMutableArray arrayWithObjects:@"a", destination.path, nil];
    for (NSURL *url in urls) [arguments addObject:url.path];
    [arguments addObject:[@"-t" stringByAppendingString:flavor]];
    [arguments addObject:@"-mx=6"];
    RunCLI(arguments);
}

- (void)compress7z:(NSPasteboard *)pasteboard
          userData:(NSString *)userData
             error:(NSString **)error {
    [self compressTo:@".7z" flavor:@"7z" error:error pasteboard:pasteboard];
}

- (void)compressZip:(NSPasteboard *)pasteboard
           userData:(NSString *)userData
              error:(NSString **)error {
    [self compressTo:@".zip" flavor:@"zip" error:error pasteboard:pasteboard];
}

@end

static BloodZipServiceDelegate *gDelegate = nil;

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        gDelegate = [[BloodZipServiceDelegate alloc] init];
        app.delegate = gDelegate;
        [app setServicesProvider:gDelegate];
        // Updating an installed app can otherwise leave the Services menu showing the old list
        // until logout. Ask the system to rescan the provider's declared NSServices now.
        NSUpdateDynamicServices();
        [app run];
    }
    return 0;
}
