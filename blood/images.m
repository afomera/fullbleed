// ImageIO and URLSession adapter. Blood owns resource policy and retry state transitions.
#import <ImageIO/ImageIO.h>

extern void fullbleed_image_limits(Key *,size_t);
extern bool fullbleed_image_response(Key,int64_t);
extern bool fullbleed_image_chunk(Key,Key);
extern bool fullbleed_image_type(STR(type));
extern Key fullbleed_image_scheme(STR(scheme),STR(host),bool);
extern void fullbleed_image_plan(Key,STR(file),STR(doc),STR(host),STR(title),bool,bool,bool,bool,Key);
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
// A synchronous result for one TextKit run. Never share this stack slot
// between calls or capture it in an asynchronous completion handler.
typedef struct { NSString *key; NSURL *url; NSImage *image; NSString *label; BOOL remote; } FBPictureSlot;
void fullbleed_picture_label(Key slot,STR(text),bool remote){
    FBPictureSlot *p=(FBPictureSlot *)slot;
    p->label=READ(text);p->remote=remote;
}
void fullbleed_fetch_picture(Key slot,Key timeout){
    FBPictureSlot *p=(FBPictureSlot *)slot;
    NSString *src=p->key;
    [pendingImages addObject:src];[failedImages removeObject:src];
    NSURLSessionConfiguration *config=NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.HTTPShouldSetCookies=NO;config.HTTPCookieStorage=nil;config.URLCredentialStorage=nil;
    config.URLCache=nil;config.timeoutIntervalForResource=timeout;
    ImageRequest *receiver=[ImageRequest new];
    receiver.key=src;receiver.bytes=[NSMutableData data];
    NSURLSession *session=[NSURLSession sessionWithConfiguration:config delegate:receiver delegateQueue:nil];
    [[session dataTaskWithURL:p->url] resume];
}
bool fullbleed_local_picture(Key slot,STR(path)){
    NSString *file=[READ(path) stringByStandardizingPath];
    NSDictionary *info=[NSFileManager.defaultManager attributesOfItemAtPath:file error:nil];
    if(![info.fileType isEqual:NSFileTypeRegular] || info.fileSize>imageLimits[ImageBytes])return false;
    NSArray *key=@[file,info.fileModificationDate,@(info.fileSize)];
    NSImage *image=[pictures objectForKey:key];
    if(!image){
        image=decodePicture([NSData dataWithContentsOfFile:file options:NSDataReadingMappedIfSafe error:nil]);
        cachePicture(key,image);
    }
    ((FBPictureSlot *)slot)->image=image;
    return image!=nil;
}
static void documentPicture(FBPictureSlot *p,NSString *src,NSString *alt,BOOL clicked){
    prepareImages();
    p->image=[pictures objectForKey:src];
    if(p->image)return;
    p->key=src;p->url=[NSURL URLWithString:src];
    Key scheme=pictureScheme(p->url);
    NSString *file=scheme==FileImage?p->url.path:scheme==LocalImage?(src.stringByRemovingPercentEncoding?:src):nil;
    NSString *host=scheme==WebImage?p->url.host:nil;
    fullbleed_image_plan((Key)p,FB_TEXT(file?:@""),FB_TEXT(pathForImages?:@""),
        FB_TEXT(host?:@""),FB_TEXT(alt),[preferences[@"remote_images"] boolValue],clicked,
        [pendingImages containsObject:src],[failedImages containsObject:src],pendingImages.count);
}
