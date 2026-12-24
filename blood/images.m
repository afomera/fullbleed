// ImageIO and URLSession adapter. Blood owns resource policy and retry state transitions.
#import <ImageIO/ImageIO.h>

extern void fullbleed_image_limits(Key *,size_t);
extern bool fullbleed_image_response(Key,int64_t);
extern bool fullbleed_image_chunk(Key,Key);
extern bool fullbleed_image_type(STR(type));
extern Key fullbleed_image_scheme(STR(scheme),STR(host),bool);
extern Key fullbleed_image_plan(STR(file),STR(doc),STR(host),STR(title),bool,bool,bool,bool,Key);
enum { ImageBytes, ThumbnailPixels, CacheBytes, CacheEntries, ImageLimitCount };
static Key imageLimits[ImageLimitCount];
static NSCache *pictures;
static NSMutableSet *pendingImages,*failedImages;
static void prepareImages(void){
    if(pictures)return;
    fullbleed_image_limits(imageLimits,ImageLimitCount);
    pictures=[NSCache new];pictures.totalCostLimit=imageLimits[CacheBytes];pictures.countLimit=imageLimits[CacheEntries];
    pendingImages=[NSMutableSet set];failedImages=[NSMutableSet set];
}
static NSImage *decodePicture(NSData *bytes){
    if(!bytes.length || bytes.length>imageLimits[ImageBytes])return nil;
    CGImageSourceRef source=CGImageSourceCreateWithData((__bridge CFDataRef)bytes,NULL);
    if(!source)return nil;
    NSString *uti=(__bridge NSString *)CGImageSourceGetType(source);
    BOOL allowed=uti && fullbleed_image_type(FB_TEXT(uti));
    NSDictionary *opts=@{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
        (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@(imageLimits[ThumbnailPixels]),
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
enum { InvalidImage, LocalImage, FileImage, WebImage };
static Key pictureScheme(NSURL *url){
    return fullbleed_image_scheme(FB_TEXT(url.scheme?:@""),FB_TEXT(url.host?:@""),url.user!=nil || url.password!=nil);
}

@interface ImageRequest:NSObject<NSURLSessionDataDelegate>
@property NSString *key;
@property NSMutableData *bytes;
@end
@implementation ImageRequest
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest *))completion{
    completion(pictureScheme(request.URL)==WebImage?request:nil);
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task
    didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))completion{
    NSInteger status=[(NSHTTPURLResponse *)response statusCode];
    BOOL ok=fullbleed_image_response(status,response.expectedContentLength);
    completion(ok?NSURLSessionResponseAllow:NSURLSessionResponseCancel);
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data{
    if(!fullbleed_image_chunk(self.bytes.length,data.length)){[task cancel];return;}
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
static void requestPicture(NSURL *url,NSString *src){
    [pendingImages addObject:src];[failedImages removeObject:src];
    NSURLSessionConfiguration *config=NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.HTTPShouldSetCookies=NO;config.HTTPCookieStorage=nil;config.URLCredentialStorage=nil;
    config.URLCache=nil;config.timeoutIntervalForResource=25;
    ImageRequest *receiver=[ImageRequest new];
    receiver.key=src;receiver.bytes=[NSMutableData data];
    NSURLSession *session=[NSURLSession sessionWithConfiguration:config delegate:receiver delegateQueue:nil];
    [[session dataTaskWithURL:url] resume];
}
static NSImage *documentPicture(NSString *src,NSString *alt,BOOL clicked,NSDictionary **placeholder){
    prepareImages();
    NSImage *cached=[pictures objectForKey:src];
    if(cached)return cached;
    NSURL *url=[NSURL URLWithString:src];
    Key scheme=pictureScheme(url);
    NSString *file=scheme==FileImage?url.path:scheme==LocalImage?(src.stringByRemovingPercentEncoding?:src):nil;
    NSString *host=scheme==WebImage?url.host:nil;
    NSDictionary *plan=bloodJSON(fullbleed_image_plan(FB_TEXT(file?:@""),FB_TEXT(pathForImages?:@""),
        FB_TEXT(host?:@""),FB_TEXT(alt),[preferences[@"remote_images"] boolValue],clicked,
        [pendingImages containsObject:src],[failedImages containsObject:src],pendingImages.count));
    if(placeholder)*placeholder=plan;
    if([plan[@"fetch"] boolValue])requestPicture(url,src);
    if(![plan[@"path"] length] || clicked)return nil;
    file=[plan[@"path"] stringByStandardizingPath];
    NSDictionary *info=[NSFileManager.defaultManager attributesOfItemAtPath:file error:nil];
    if(![info.fileType isEqual:NSFileTypeRegular] || info.fileSize>imageLimits[ImageBytes])return nil;
    NSArray *key=@[file,info.fileModificationDate,@(info.fileSize)];
    NSImage *image=[pictures objectForKey:key];
    if(!image){
        image=decodePicture([NSData dataWithContentsOfFile:file options:NSDataReadingMappedIfSafe error:nil]);
        cachePicture(key,image);
    }
    return image;
}
