// Resolve local files relative to the Markdown document. Network requests
// only start on a click or when the user enables automatic remote images.
#import <ImageIO/ImageIO.h>

static const NSUInteger imageLimit=24*1024*1024;
static NSCache *pictures;
static NSMutableSet *pendingImages,*failedImages;
static void prepareImages(void){
    if(pictures)return;
    pictures=[NSCache new];pictures.totalCostLimit=96*1024*1024;pictures.countLimit=80;
    pendingImages=[NSMutableSet set];failedImages=[NSMutableSet set];
}
static NSImage *decodePicture(NSData *bytes){
    if(!bytes.length || bytes.length>imageLimit)return nil;
    CGImageSourceRef source=CGImageSourceCreateWithData((__bridge CFDataRef)bytes,NULL);
    if(!source)return nil;
    NSString *uti=(__bridge NSString *)CGImageSourceGetType(source);
    BOOL allowed=uti && [@[@"public.png",@"public.jpeg",@"org.webmproject.webp",@"public.webp",
        @"com.compuserve.gif",@"public.avif",@"public.heic",@"public.heif",@"public.tiff",@"com.microsoft.bmp"] containsObject:uti];
    NSDictionary *opts=@{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
        (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@4096,
        (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@YES};
    CGImageRef cg=allowed?CGImageSourceCreateThumbnailAtIndex(source,0,(__bridge CFDictionaryRef)opts):NULL;
    CFRelease(source);
    if(!cg)return nil;
    NSImage *image=[[NSImage alloc] initWithCGImage:cg size:NSZeroSize];
    CGImageRelease(cg);
    return image;
}
static void cachePicture(id key,NSImage *image){
    if(image)[pictures setObject:image forKey:key cost:(NSUInteger)(image.size.width*image.size.height*4)];
}
static NSURL *webPicture(NSString *src){
    NSURL *url=[NSURL URLWithString:src];
    return url.host.length && !url.user && !url.password &&
        [@[@"https",@"http"] containsObject:url.scheme.lowercaseString]?url:nil;
}

@interface ImageRequest:NSObject<NSURLSessionDataDelegate>
@property NSString *key;
@property NSMutableData *bytes;
@end
@implementation ImageRequest
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest *))completion{
    completion(webPicture(request.URL.absoluteString)?request:nil);
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task
    didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))completion{
    NSInteger status=[(NSHTTPURLResponse *)response statusCode];
    BOOL ok=status>=200 && status<300 && response.expectedContentLength<=(int64_t)imageLimit;
    completion(ok?NSURLSessionResponseAllow:NSURLSessionResponseCancel);
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data{
    if(self.bytes.length+data.length>imageLimit){[task cancel];return;}
    [self.bytes appendData:data];
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error{
    NSImage *image=error?nil:decodePicture(self.bytes);
    NSString *key=self.key;
    [session finishTasksAndInvalidate];
    dispatch_async(dispatch_get_main_queue(),^{
        [pendingImages removeObject:key];
        if(image)cachePicture(key,image);
        else [failedImages addObject:key];
        if(!sourceText.hasMarkedText && !pageText.hasMarkedText)drawPage();
    });
}
@end
static void requestPicture(NSString *src){
    prepareImages();
    NSURL *url=webPicture(src);
    if(!url || [pendingImages containsObject:src] || pendingImages.count>=6)return;
    [pendingImages addObject:src];[failedImages removeObject:src];
    NSURLSessionConfiguration *config=NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.HTTPShouldSetCookies=NO;config.HTTPCookieStorage=nil;config.URLCredentialStorage=nil;
    config.URLCache=nil;config.timeoutIntervalForResource=25;
    ImageRequest *receiver=[ImageRequest new];
    receiver.key=src;receiver.bytes=[NSMutableData data];
    NSURLSession *session=[NSURLSession sessionWithConfiguration:config delegate:receiver delegateQueue:nil];
    [[session dataTaskWithURL:url] resume];
}
static NSImage *documentPicture(NSString *src){
    if(!src.length)return nil;
    prepareImages();
    if(webPicture(src)){
        NSImage *cached=[pictures objectForKey:src];
        if(!cached && [preferences[@"remote_images"] boolValue] && ![failedImages containsObject:src])
            requestPicture(src);
        return cached;
    }
    NSString *file=src.stringByRemovingPercentEncoding?:src;
    if([src hasPrefix:@"file:"]){
        NSURL *url=[NSURL URLWithString:src];
        if(!url.isFileURL || (url.host.length && ![url.host isEqual:@"localhost"]))return nil;
        file=url.path;
    }else if([src containsString:@"://"])return nil;
    file=file.stringByExpandingTildeInPath;
    if(!file.isAbsolutePath){
        if(!pathForImages.length)return nil;
        file=[pathForImages.stringByDeletingLastPathComponent stringByAppendingPathComponent:file];
    }
    file=file.stringByStandardizingPath;
    if(![@[@"png",@"jpg",@"jpeg",@"webp",@"gif",@"avif",@"heic",@"heif",@"tiff",@"tif",@"bmp"] containsObject:file.pathExtension.lowercaseString])return nil;
    NSDictionary *info=[NSFileManager.defaultManager attributesOfItemAtPath:file error:nil];
    if(![info.fileType isEqual:NSFileTypeRegular] || info.fileSize>imageLimit)return nil;
    NSArray *key=@[file,info.fileModificationDate,@(info.fileSize)];
    NSImage *image=[pictures objectForKey:key];
    if(!image){
        image=decodePicture([NSData dataWithContentsOfFile:file options:NSDataReadingMappedIfSafe error:nil]);
        cachePicture(key,image);
    }
    return image;
}
