#import <TargetConditionals.h>
#if TARGET_OS_OSX
#import <AppKit/AppKit.h>
#define PlatformView NSView
#else
#import <UIKit/UIKit.h>
#define PlatformView UIView
#endif

#define CAML_NAME_SPACE
#include <caml/callback.h>
#include <caml/memory.h>
#include <caml/mlvalues.h>

enum { Width = 360, Height = 600, Stride = 4 * Width };

// All calls run on the main thread. The image provider owns a copy, not OCaml bytes.
static CGImageRef render(int x, int y) {
    CAMLparam0();
    CAMLlocal1(frame);
    const value *callback = caml_named_value("switchyard_frame");
    if (!callback) abort();
    frame = caml_callback2(*callback, Val_int(x), Val_int(y));
    if (!Is_block(frame) || Tag_val(frame) != String_tag ||
        caml_string_length(frame) != Stride * Height) abort();

    CFDataRef data = CFDataCreate(NULL, Bytes_val(frame), Stride * Height);
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGImageRef image = CGImageCreate(Width, Height, 8, 32, Stride, rgb,
        kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast,
        provider, NULL, false, kCGRenderingIntentDefault);
    CGColorSpaceRelease(rgb);
    CGDataProviderRelease(provider);
    CFRelease(data);
    CAMLreturnT(CGImageRef, image);
}

@interface FrameView : PlatformView
@end

@implementation FrameView {
    CGImageRef image;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        image = render(-1, -1);
#if !TARGET_OS_OSX
        self.contentMode = UIViewContentModeRedraw;
#endif
    }
    return self;
}

- (void)dealloc { CGImageRelease(image); }

- (CGRect)imageRect {
#if TARGET_OS_OSX
    CGRect area = self.safeAreaRect;
#else
    CGRect area = UIEdgeInsetsInsetRect(self.bounds, self.safeAreaInsets);
#endif
    CGFloat scale = MIN(area.size.width / Width, area.size.height / Height);
    return CGRectMake(CGRectGetMidX(area) - Width * scale / 2,
                      CGRectGetMidY(area) - Height * scale / 2,
                      Width * scale, Height * scale);
}

- (void)drawRect:(CGRect)dirty {
#if TARGET_OS_OSX
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
#else
    CGContextRef ctx = UIGraphicsGetCurrentContext();
#endif
    CGContextSetGrayFillColor(ctx, 0, 1);
    CGContextFillRect(ctx, self.bounds);
    CGRect rect = self.imageRect;
    CGContextSaveGState(ctx);
    CGContextSetInterpolationQuality(ctx, kCGInterpolationNone);
    CGContextTranslateCTM(ctx, 0, 2 * CGRectGetMidY(rect));
    CGContextScaleCTM(ctx, 1, -1);
    CGContextDrawImage(ctx, rect, image);
    CGContextRestoreGState(ctx);
}

- (void)press:(CGPoint)p {
    CGRect rect = self.imageRect;
    if (!CGRectContainsPoint(rect, p)) return;
    int x = (p.x - rect.origin.x) * Width / rect.size.width;
    int y = (p.y - rect.origin.y) * Height / rect.size.height;
    CGImageRelease(image);
    image = render(x, y);
    [self setNeedsDisplayInRect:self.bounds];
}

#if TARGET_OS_OSX
- (BOOL)isFlipped { return YES; }
- (void)mouseDown:(NSEvent *)event {
    [self press:[self convertPoint:event.locationInWindow fromView:nil]];
}
#else
- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    [self setNeedsDisplay];
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self press:[touches.anyObject locationInView:self]];
}
#endif
@end

#if TARGET_OS_OSX
@interface AppDelegate : NSObject <NSApplicationDelegate>
@property(strong) NSWindow *window;
@end
@implementation AppDelegate
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    NSRect rect = NSMakeRect(0, 0, Width, Height);
    self.window = [[NSWindow alloc] initWithContentRect:rect
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                  NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable
        backing:NSBackingStoreBuffered defer:NO];
    self.window.releasedWhenClosed = NO;
    self.window.title = @"Switchyard";
    self.window.contentView = [[FrameView alloc] initWithFrame:rect];
    [self.window center];
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app { return YES; }
@end
#else
@interface AppDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation AppDelegate
@end

@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property(strong, nonatomic) UIWindow *window;
@end
@implementation SceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session
      options:(UISceneConnectionOptions *)options {
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    UIViewController *controller = [UIViewController new];
    controller.view = [[FrameView alloc] initWithFrame:self.window.bounds];
    self.window.rootViewController = controller;
    [self.window makeKeyAndVisible];
}
@end
#endif

int main(int argc, char **argv) {
    @autoreleasepool {
        caml_startup(argv);
#if TARGET_OS_OSX
        NSApplication *app = NSApplication.sharedApplication;
        __attribute__((objc_precise_lifetime)) AppDelegate *delegate = [AppDelegate new];
        app.delegate = delegate;
        [app run];
        return 0;
#else
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class));
#endif
    }
}
