# React Native Image Picker with GPS

Custom React Native module for picking images and videos with GPS metadata preservation.

## Features

✅ **GPS Coordinates** - Extracts GPS from both photos (EXIF) and videos (metadata)  
✅ **No Compression** - Uses PHPicker (iOS 14+) to preserve original quality  
✅ **Cross-Platform** - Works on Android and iOS  
✅ **Unified API** - Same interface for both platforms  

## Installation

Copy these files to your React Native project:

### Android
- `android/app/src/main/java/com/awesomeproject/LegacyImagePickerModule.kt`
- `android/app/src/main/java/com/awesomeproject/LegacyImagePickerPackage.kt`

Register in `MainApplication.kt`:
```kotlin
override fun getPackages(): List<ReactPackage> {
    return PackageList(this).packages.apply {
        add(LegacyImagePickerPackage())
    }
}
```

### iOS
- `ios/LegacyImagePicker.m`

Add to Xcode project and update `Info.plist`:
```xml
<key>NSPhotoLibraryUsageDescription</key>
<string>We need access to your photo library</string>
```

### JavaScript
- `LegacyImagePicker.ts`

## Usage

```typescript
import LegacyImagePicker from './LegacyImagePicker';

const result = await LegacyImagePicker.openPicker();

console.log(result.latitude, result.longitude); // GPS coordinates
console.log(result.uri); // File URI
console.log(result.type); // 'image' or 'video'
```

## Result Format

```typescript
{
  uri: string;
  path?: string;
  filename?: string;
  type: 'image' | 'video';
  latitude?: number;        // Normalized GPS (from any source)
  longitude?: number;       // Normalized GPS (from any source)
  exifLatitude?: number;    // GPS from EXIF (photos only)
  exifLongitude?: number;   // GPS from EXIF (photos only)
  videoLatitude?: number;   // GPS from video metadata
  videoLongitude?: number;  // GPS from video metadata
}
```

## Why This Module?

Standard libraries like `react-native-image-picker`:
- ❌ Don't return GPS for videos
- ❌ Use Photo Picker on Android 13+ which strips EXIF
- ❌ Compress videos, losing metadata

This module:
- ✅ Returns GPS for both photos and videos
- ✅ Uses legacy picker to preserve metadata
- ✅ No compression on iOS (PHPicker)

## License

MIT
