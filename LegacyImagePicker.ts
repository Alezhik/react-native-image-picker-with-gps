import { NativeModules } from 'react-native';

interface LegacyImagePickerOptions {
  useLegacyPicker?: boolean;  // true = старий пікер, false = новий Photo Picker
}

interface LegacyImagePickerResult {
  uri: string;
  path?: string;
  filename?: string;
  mime?: string;
  type?: 'image' | 'video';
  latitude?: number;          // Нормалізовані координати (з будь-якого джерела)
  longitude?: number;         // Нормалізовані координати (з будь-якого джерела)
  exifLatitude?: number;      // GPS з EXIF (тільки для фото)
  exifLongitude?: number;     // GPS з EXIF (тільки для фото)
  videoLatitude?: number;     // GPS з відео метаданих
  videoLongitude?: number;    // GPS з відео метаданих
  videoLocationRaw?: string;  // Оригінальний рядок GPS з відео
  exifError?: string;
  videoMetadataError?: string;
}

interface LegacyImagePickerModule {
  openPicker(options?: LegacyImagePickerOptions): Promise<LegacyImagePickerResult>;
}

const { LegacyImagePicker } = NativeModules;

const LegacyImagePickerWithLogs: LegacyImagePickerModule = {
  async openPicker(options?: LegacyImagePickerOptions): Promise<LegacyImagePickerResult> {
    console.log('[LegacyImagePicker] openPicker викликано з опціями:', options);
    try {
      const result = await LegacyImagePicker.openPicker(options || {});
      
      // Нормалізуємо GPS координати - беремо перші знайдені
      const normalized = {
        ...result,
        latitude: result.latitude || result.exifLatitude || result.videoLatitude,
        longitude: result.longitude || result.exifLongitude || result.videoLongitude,
      };
      
      console.log('[LegacyImagePicker] Результат:', JSON.stringify(normalized, null, 2));
      return normalized;
    } catch (error) {
      console.error('[LegacyImagePicker] Помилка:', error);
      throw error;
    }
  }
};

export default LegacyImagePickerWithLogs;
