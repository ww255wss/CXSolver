#import <Foundation/Foundation.h>
#import "CXSolver.h"

%ctor {
    @autoreleasepool {
        [[CXSolver shared] start];
    }
}
