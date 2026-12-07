#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <ImageIO/ImageIO.h>

size_t scrollable_color_thumbnail(const unsigned char *bytes, size_t length,
                                  unsigned char pixels[48 * 48 * 4]) {
    size_t count = 0;
    CFDataRef data = CFDataCreateWithBytesNoCopy(NULL, bytes, length, kCFAllocatorNull);
    if (!data) return 0;
    CGImageSourceRef source = CGImageSourceCreateWithData(data, NULL);
    if (!source) {
        CFRelease(data);
        return 0;
    }

    CFDictionaryRef properties = CGImageSourceCopyPropertiesAtIndex(source, 0, NULL);
    int width = 0, height = 0;
    if (properties) {
        CFNumberRef w = CFDictionaryGetValue(properties, kCGImagePropertyPixelWidth);
        CFNumberRef h = CFDictionaryGetValue(properties, kCGImagePropertyPixelHeight);
        if (w && CFGetTypeID(w) == CFNumberGetTypeID())
            CFNumberGetValue(w, kCFNumberIntType, &width);
        if (h && CFGetTypeID(h) == CFNumberGetTypeID())
            CFNumberGetValue(h, kCFNumberIntType, &height);
        CFRelease(properties);
    }

    if (width > 0 && height > 0 && width <= 32768 && height <= 32768 &&
        width <= 100000000 / height) {
        int side = 48;
        CFNumberRef size = CFNumberCreate(NULL, kCFNumberIntType, &side);
        const void *keys[] = {kCGImageSourceThumbnailMaxPixelSize,
                              kCGImageSourceCreateThumbnailFromImageAlways,
                              kCGImageSourceCreateThumbnailWithTransform};
        const void *values[] = {size, kCFBooleanTrue, kCFBooleanTrue};
        CFDictionaryRef options = size ? CFDictionaryCreate(NULL, keys, values, 3,
            &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks) : NULL;
        CGImageRef image = options ? CGImageSourceCreateThumbnailAtIndex(source, 0, options) : NULL;
        if (options) CFRelease(options);
        if (size) CFRelease(size);
        if (image) {
            size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
            CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
            CGContextRef context = srgb && w > 0 && w <= 48 && h > 0 && h <= 48
                ? CGBitmapContextCreate(pixels, w, h, 8, w * 4, srgb,
                    kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big) : NULL;
            if (context) {
                CGContextDrawImage(context, CGRectMake(0, 0, w, h), image);
                CGContextRelease(context);
                count = w * h;
            }
            if (srgb) CGColorSpaceRelease(srgb);
            CGImageRelease(image);
        }
    }
    CFRelease(source);
    CFRelease(data);
    return count;
}
