// ImageIO and URLSession adapter. Blood owns resource policy and retry state transitions.
#import <ImageIO/ImageIO.h>

extern void fullbleed_image_finished(NSString *,NSImage *);
extern bool fullbleed_image_response(Key,int64_t);
extern bool fullbleed_image_chunk(Key,Key);
extern NSImage *fullbleed_decode_picture(NSData *);
extern bool fullbleed_image_redirect(NSURL *);
typedef struct { __unsafe_unretained id assets,path; bool automatic; } PictureContext;
static NSMutableDictionary *artwork;
PictureContext fullbleed_picture_context(void){
    if(!artwork)artwork=[NSMutableDictionary dictionary];
    return (PictureContext){artwork,pathForImages,[preferences[@"remote_images"] boolValue]};
}
NSDictionary *fullbleed_thumbnail_options(Key size){
    return @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
        (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@(size),
        (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@YES};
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
    dispatch_async(dispatch_get_main_queue(),^{fullbleed_image_finished(key,image);});
}
@end
