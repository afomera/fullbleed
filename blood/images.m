// ImageIO and URLSession adapter. Blood owns resource policy and retry state transitions.
#import <ImageIO/ImageIO.h>

extern void fullbleed_image_limits(NSCache *);
extern bool fullbleed_image_response(Key,int64_t);
extern bool fullbleed_image_chunk(Key,Key);
extern NSImage *fullbleed_decode_picture(NSData *);
extern bool fullbleed_image_redirect(NSURL *);
extern NSImage *fullbleed_image_plan(Key,NSString *,NSString *,NSString *,bool,bool,NSCache *,NSSet *,NSSet *);
static NSCache *pictures;
static NSMutableSet *pendingImages,*failedImages;
NSDictionary *fullbleed_thumbnail_options(Key size){
    return @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
        (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@(size),
        (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@YES};
}
static void cachePicture(id key,NSImage *image){
    if(image)[pictures setObject:image forKey:key cost:(NSUInteger)(image.size.width*image.size.height*4)];
}
@interface ImageRequest:NSObject<NSURLSessionDataDelegate>
@property NSString *key;
@property NSMutableData *bytes;
@end
@implementation ImageRequest
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest *))completion{
    completion(fullbleed_image_redirect(request.URL)?request:nil);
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
    NSImage *image=error?nil:fullbleed_decode_picture(self.bytes);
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
typedef struct { NSImage *image; NSString *label; BOOL remote; } FBPictureSlot;
void fullbleed_picture_label(Key slot,STR(text),bool remote){
    FBPictureSlot *p=(FBPictureSlot *)slot;
    p->label=READ(text);
    p->remote=remote;
}
static void documentPicture(FBPictureSlot *p,NSString *src,NSString *alt,BOOL clicked){
    if(!pictures){
        pictures=[NSCache new];
        fullbleed_image_limits(pictures);
        pendingImages=[NSMutableSet set];
        failedImages=[NSMutableSet set];
    }
    p->image=fullbleed_image_plan((Key)p,src,alt,pathForImages,[preferences[@"remote_images"] boolValue],
        clicked,pictures,pendingImages,failedImages);
}
