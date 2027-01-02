// A window over the whole screen for so many seconds: cover <seconds>
#import <Cocoa/Cocoa.h>
int main(int argc, char **argv)
{
	@autoreleasepool
	{
		NSApplication *app = [NSApplication sharedApplication];
		[app setActivationPolicy:NSApplicationActivationPolicyRegular];
		NSWindow *window = [[NSWindow alloc] initWithContentRect:[[NSScreen mainScreen] frame] styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
		window.opaque = YES; window.backgroundColor = [NSColor blueColor];
		[window makeKeyAndOrderFront:nil]; [app activateIgnoringOtherApps:YES];
		[NSTimer scheduledTimerWithTimeInterval:atof(argv[1]) repeats:NO block:^(NSTimer *timer) { exit(0); }];
		[app run];
	}
	return 0;
}
