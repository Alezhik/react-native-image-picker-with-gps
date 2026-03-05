#import <React/RCTBridgeModule.h>
#import <React/RCTUtils.h>
#import <UIKit/UIKit.h>
#import <Photos/Photos.h>
#import <PhotosUI/PhotosUI.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreLocation/CoreLocation.h>
#import <ImageIO/ImageIO.h>

@interface LegacyImagePicker : NSObject <RCTBridgeModule, UIImagePickerControllerDelegate, UINavigationControllerDelegate, PHPickerViewControllerDelegate>
@end

@implementation LegacyImagePicker {
    RCTPromiseResolveBlock _resolve;
    RCTPromiseRejectBlock _reject;
}

RCT_EXPORT_MODULE();

RCT_EXPORT_METHOD(openPicker:(NSDictionary *)options
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *rootVC = RCTPresentedViewController();
        if (!rootVC) {
            reject(@"NO_CONTROLLER", @"No root view controller", nil);
            return;
        }
        
        self->_resolve = resolve;
        self->_reject = reject;
        
        // Використовуємо PHPicker - він зберігає всі метадані без компресії
        if (@available(iOS 14, *)) {
            PHPickerConfiguration *config = [[PHPickerConfiguration alloc] init];
            config.selectionLimit = 1;
            config.filter = nil;  // Фото і відео
            
            PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:config];
            picker.delegate = self;
            [rootVC presentViewController:picker animated:YES completion:nil];
        } else {
            // Fallback для iOS < 14
            UIImagePickerController *picker = [[UIImagePickerController alloc] init];
            picker.delegate = self;
            picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
            picker.mediaTypes = @[@"public.image", @"public.movie"];
            picker.allowsEditing = NO;
            picker.videoQuality = UIImagePickerControllerQualityTypeHigh;
            [rootVC presentViewController:picker animated:YES completion:nil];
        }
    });
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey,id> *)info
{
    [picker dismissViewControllerAnimated:YES completion:nil];
    
    NSURL *mediaURL = info[UIImagePickerControllerImageURL] ?: info[UIImagePickerControllerMediaURL];
    if (!mediaURL) {
        _reject(@"NO_URL", @"No media URL", nil);
        return;
    }
    
    BOOL isVideo = [info[UIImagePickerControllerMediaType] isEqualToString:@"public.movie"];
    NSMutableDictionary *result = [@{
        @"uri": mediaURL.absoluteString,
        @"path": mediaURL.path,
        @"filename": mediaURL.lastPathComponent,
        @"type": isVideo ? @"video" : @"image"
    } mutableCopy];
    
    if (isVideo) {
        NSDictionary *coords = [self getVideoLocation:mediaURL];
        if (coords) {
            [result addEntriesFromDictionary:coords];
        }
    } else {
        NSDictionary *coords = [self getImageLocation:mediaURL];
        if (coords) {
            [result addEntriesFromDictionary:coords];
        }
    }
    
    _resolve(result);
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker
{
    [picker dismissViewControllerAnimated:YES completion:nil];
    _reject(@"CANCELLED", @"User cancelled", nil);
}

// PHPicker delegate (iOS 14+)
- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results API_AVAILABLE(ios(14))
{
    [picker dismissViewControllerAnimated:YES completion:nil];
    
    if (results.count == 0) {
        _reject(@"CANCELLED", @"User cancelled", nil);
        return;
    }
    
    PHPickerResult *result = results.firstObject;
    NSItemProvider *provider = result.itemProvider;
    
    // Перевіряємо чи це відео
    if ([provider hasItemConformingToTypeIdentifier:@"public.movie"]) {
        [provider loadFileRepresentationForTypeIdentifier:@"public.movie" completionHandler:^(NSURL *url, NSError *error) {
            if (error || !url) {
                self->_reject(@"ERROR", error.localizedDescription, error);
                return;
            }
            
            // Копіюємо файл в tmp
            NSURL *tmpURL = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:url.lastPathComponent]];
            [[NSFileManager defaultManager] copyItemAtURL:url toURL:tmpURL error:nil];
            
            dispatch_async(dispatch_get_main_queue(), ^{
                NSMutableDictionary *data = [@{
                    @"uri": tmpURL.absoluteString,
                    @"path": tmpURL.path,
                    @"filename": tmpURL.lastPathComponent,
                    @"type": @"video"
                } mutableCopy];
                
                NSDictionary *coords = [self getVideoLocation:tmpURL];
                if (coords) [data addEntriesFromDictionary:coords];
                
                self->_resolve(data);
            });
        }];
    }
    // Перевіряємо чи це фото
    else if ([provider hasItemConformingToTypeIdentifier:@"public.image"]) {
        [provider loadFileRepresentationForTypeIdentifier:@"public.image" completionHandler:^(NSURL *url, NSError *error) {
            if (error || !url) {
                self->_reject(@"ERROR", error.localizedDescription, error);
                return;
            }
            
            // Копіюємо файл в tmp
            NSURL *tmpURL = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:url.lastPathComponent]];
            [[NSFileManager defaultManager] copyItemAtURL:url toURL:tmpURL error:nil];
            
            dispatch_async(dispatch_get_main_queue(), ^{
                NSMutableDictionary *data = [@{
                    @"uri": tmpURL.absoluteString,
                    @"path": tmpURL.path,
                    @"filename": tmpURL.lastPathComponent,
                    @"type": @"image"
                } mutableCopy];
                
                NSDictionary *coords = [self getImageLocation:tmpURL];
                if (coords) [data addEntriesFromDictionary:coords];
                
                self->_resolve(data);
            });
        }];
    } else {
        _reject(@"UNSUPPORTED", @"Unsupported media type", nil);
    }
}

- (NSDictionary *)getImageLocation:(NSURL *)url
{
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (!source) return nil;
    
    NSDictionary *metadata = (__bridge_transfer NSDictionary *)CGImageSourceCopyPropertiesAtIndex(source, 0, NULL);
    CFRelease(source);
    
    NSDictionary *gpsInfo = metadata[(NSString *)kCGImagePropertyGPSDictionary];
    if (!gpsInfo) return nil;
    
    NSNumber *latitude = gpsInfo[(NSString *)kCGImagePropertyGPSLatitude];
    NSNumber *longitude = gpsInfo[(NSString *)kCGImagePropertyGPSLongitude];
    NSString *latRef = gpsInfo[(NSString *)kCGImagePropertyGPSLatitudeRef];
    NSString *lonRef = gpsInfo[(NSString *)kCGImagePropertyGPSLongitudeRef];
    
    if (!latitude || !longitude) return nil;
    
    double lat = [latitude doubleValue];
    double lon = [longitude doubleValue];
    
    if ([latRef isEqualToString:@"S"]) lat = -lat;
    if ([lonRef isEqualToString:@"W"]) lon = -lon;
    
    return @{
        @"exifLatitude": @(lat),
        @"exifLongitude": @(lon)
    };
}

- (NSDictionary *)getVideoLocation:(NSURL *)url
{
    AVAsset *asset = [AVAsset assetWithURL:url];
    
    NSLog(@"[LegacyImagePicker] Checking video metadata for: %@", url.lastPathComponent);
    NSLog(@"[LegacyImagePicker] Total metadata items: %lu", (unsigned long)asset.metadata.count);
    
    for (AVMetadataItem *item in asset.metadata) {
        NSLog(@"[LegacyImagePicker] Metadata key: %@ commonKey: %@", item.key, item.commonKey);
        
        if ([item.commonKey isEqualToString:AVMetadataCommonKeyLocation]) {
            NSLog(@"[LegacyImagePicker] Found location metadata!");
            
            if (item.stringValue) {
                NSLog(@"[LegacyImagePicker] Location string: %@", item.stringValue);
                NSDictionary *coords = [self parseISO6709:item.stringValue];
                if (coords) return coords;
            }
            
            if (item.dataValue) {
                NSLog(@"[LegacyImagePicker] Location data length: %lu", (unsigned long)item.dataValue.length);
                @try {
                    NSError *error = nil;
                    CLLocation *location = [NSKeyedUnarchiver unarchivedObjectOfClass:[CLLocation class] fromData:item.dataValue error:&error];
                    if (location) {
                        NSLog(@"[LegacyImagePicker] Decoded CLLocation: %f, %f", location.coordinate.latitude, location.coordinate.longitude);
                        return @{
                            @"videoLatitude": @(location.coordinate.latitude),
                            @"videoLongitude": @(location.coordinate.longitude)
                        };
                    } else if (error) {
                        NSLog(@"[LegacyImagePicker] CLLocation decode error: %@", error);
                    }
                } @catch (NSException *exception) {
                    NSLog(@"[LegacyImagePicker] Exception decoding location: %@", exception);
                }
            }
        }
    }
    
    NSLog(@"[LegacyImagePicker] No location found in video metadata");
    return nil;
}

- (NSDictionary *)parseISO6709:(NSString *)string
{
    NSString *cleaned = [[string stringByReplacingOccurrencesOfString:@"/" withString:@""] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    
    NSError *error = nil;
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:@"([+-]?\\d+\\.\\d+)([+-]?\\d+\\.\\d+)" options:0 error:&error];
    if (error) return nil;
    
    NSTextCheckingResult *match = [regex firstMatchInString:cleaned options:0 range:NSMakeRange(0, cleaned.length)];
    if (!match || match.numberOfRanges != 3) return nil;
    
    NSString *latStr = [cleaned substringWithRange:[match rangeAtIndex:1]];
    NSString *lonStr = [cleaned substringWithRange:[match rangeAtIndex:2]];
    
    return @{
        @"videoLatitude": @([latStr doubleValue]),
        @"videoLongitude": @([lonStr doubleValue]),
        @"videoLocationRaw": string
    };
}

+ (BOOL)requiresMainQueueSetup
{
    return NO;
}

@end
