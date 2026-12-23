//
//  lock.m
//  Mousecape
//
//  Lets only one process at a time change the cursors.
//

#import "lock.h"
#import "MCPrefs.h"
#import <fcntl.h>
#import <limits.h>
#import <sys/file.h>
#import <unistd.h>

static const NSTimeInterval longestWait = 10;

// Opens the lock file in the user's own temporary folder. Asked from the system rather than
// taken from TMPDIR, which can differ between the app, the agent and a shell. -1 on failure.
static int openLockFile(void) {
    char folder[PATH_MAX];
    size_t length = confstr(_CS_DARWIN_USER_TEMP_DIR, folder, sizeof folder);
    if (length == 0 || length > sizeof folder)
        return -1;
    NSString *path = [@(folder) stringByAppendingPathComponent:@"com.alexzielenski.mousecape.lock"];
    return open(path.fileSystemRepresentation, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0600);
}

BOOL MCWithCursorLock(BOOL (^work)(void)) {
    // Threads of this process wait for each other here; the same thread may come in again.
    static NSRecursiveLock *threadLock = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ threadLock = [[NSRecursiveLock alloc] init]; });
    static NSUInteger depth = 0;    // guarded by threadLock

    [threadLock lock];
    int file = -1;
    if (depth++ == 0) {
        file = openLockFile();
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:longestWait];
        while (file >= 0 && flock(file, LOCK_EX | LOCK_NB) != 0) {
            if (deadline.timeIntervalSinceNow < 0) {
                MMLog(YELLOW "Another Mousecape process is still busy with the cursors; going ahead" RESET);
                break;
            }
            usleep(50 * 1000);
        }
        // What the other process stored has to be seen here.
        CFPreferencesAppSynchronize((CFStringRef)kMCDomain);
    }
    BOOL result = work();
    if (--depth == 0) {
        CFPreferencesAppSynchronize((CFStringRef)kMCDomain);
        if (file >= 0)
            close(file);        // releases the lock
    }
    [threadLock unlock];
    return result;
}
