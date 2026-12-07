#import <Foundation/Foundation.h>
#include <string.h>

size_t scrollable_source_host(const unsigned char *url, size_t len,
                              unsigned char *output, size_t capacity) {
    @autoreleasepool {
        NSString *input = [[NSString alloc] initWithBytes:url length:len encoding:NSUTF8StringEncoding];
        if (!input) return 0;
        NSURL *parsed = [NSURL URLWithString:input];
        const char *host = parsed.host.UTF8String;
        if (!host) return 0;
        size_t count = strlen(host);
        if (count > capacity) return 0;
        memcpy(output, host, count);
        return count;
    }
}
