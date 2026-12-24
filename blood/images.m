// ImageIO and URLSession adapter. Blood owns resource policy and retry state transitions.
#import <ImageIO/ImageIO.h>

extern void fullbleed_image_finished(NSString *,NSImage *);
extern bool fullbleed_accept_image(NSURLResponse *);
extern void fullbleed_receive_image(NSMutableData *,NSURLSessionDataTask *,NSData *);
extern NSImage *fullbleed_decode_picture(NSData *);
extern bool fullbleed_image_redirect(NSURL *);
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
    completion(fullbleed_accept_image(response)?NSURLSessionResponseAllow:NSURLSessionResponseCancel);
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data{
    fullbleed_receive_image(self.bytes,task,data);
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error{
    NSImage *image=error?nil:fullbleed_decode_picture(self.bytes);
    NSString *key=self.key;
    [session finishTasksAndInvalidate];
    dispatch_async(dispatch_get_main_queue(),^{fullbleed_image_finished(key,image);});
}
@end
