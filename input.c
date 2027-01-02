// Input of a player through the window server: input click|move <x> <y> | wheel <x> <y> <lines> | key <code> | command <code> | type <text>
#include <ApplicationServices/ApplicationServices.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void Mouse(CGEventType type, CGPoint at)
{
	CGEventRef event = CGEventCreateMouseEvent(NULL, type, at, kCGMouseButtonLeft);
	CGEventPost(kCGHIDEventTap, event); CFRelease(event); usleep(60000);
}

static void Key(CGKeyCode code, int down)
{
	CGEventRef event = CGEventCreateKeyboardEvent(NULL, code, down);
	CGEventPost(kCGHIDEventTap, event); CFRelease(event); usleep(40000);
}

int main(int argc, char **argv)
{
	static const char *keys = "asdfhgzxcv\001bqweryt123465=97-80]ou[ip\001lj'k;\\,/nm.\001 `";
	printf("allowed to post events: %d\n", (int)CGPreflightPostEventAccess());
	if (argc > 3 && !strcmp(argv[1], "click"))
	{
		CGPoint at = CGPointMake(atof(argv[2]), atof(argv[3]));
		Mouse(kCGEventMouseMoved, at); Mouse(kCGEventLeftMouseDown, at); Mouse(kCGEventLeftMouseUp, at);
	}
	else if (argc > 3 && !strcmp(argv[1], "move"))
		Mouse(kCGEventMouseMoved, CGPointMake(atof(argv[2]) + 1, atof(argv[3]))), Mouse(kCGEventMouseMoved, CGPointMake(atof(argv[2]), atof(argv[3])));
	else if (argc > 4 && !strcmp(argv[1], "wheel"))
	{
		Mouse(kCGEventMouseMoved, CGPointMake(atof(argv[2]), atof(argv[3])));
		CGEventRef event = CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitLine, 1, atoi(argv[4]));
		CGEventPost(kCGHIDEventTap, event); CFRelease(event); usleep(60000);
	}
	else if (argc > 2 && !strcmp(argv[1], "command"))
		for (int down = 1; down >= 0; down--)
		{
			CGEventRef event = CGEventCreateKeyboardEvent(NULL, (CGKeyCode)atoi(argv[2]), down);
			CGEventSetFlags(event, kCGEventFlagMaskCommand); CGEventPost(kCGHIDEventTap, event); CFRelease(event); usleep(60000);
		}
	else if (argc > 2 && !strcmp(argv[1], "key")) { Key((CGKeyCode)atoi(argv[2]), 1); Key((CGKeyCode)atoi(argv[2]), 0); }
	else if (argc > 2 && !strcmp(argv[1], "type"))
		for (const char *p = argv[2]; *p; p++) { const char *k = strchr(keys, *p); if (k) { Key((CGKeyCode)(k - keys), 1); Key((CGKeyCode)(k - keys), 0); } }
	return 0;
}
