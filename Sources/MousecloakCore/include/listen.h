//
//  listen.h
//  Mousecape
//
//  Created by Alex Zielenski on 2/1/14.
//  Copyright (c) 2014 Alex Zielenski. All rights reserved.
//

#ifndef Mousecape_listen_h
#define Mousecape_listen_h

#import "MCDefs.h"

extern NSString *appliedCapePathForUser(NSString *user);
// Whether the agent acts when `user` becomes the console user: only for its own user. With
// fast user switching every logged-in user's agent hears of every switch.
extern BOOL MCIsOwnConsoleUser(NSString *user);
extern void listener(void);

#endif
