import React, {useState} from 'react';
import {View, Text, Button, StyleSheet, ScrollView, Alert, PermissionsAndroid, Platform, Image} from 'react-native';
import {launchCamera} from 'react-native-image-picker';
import LegacyImagePicker from './LegacyImagePicker';

export default function App() {
  const [result, setResult] = useState<string>('');
  const [selectedImage, setSelectedImage] = useState<string | null>(null);

  const requestPermissions = async () => {
    if (Platform.OS === 'android') {
      const permissions = [
        PermissionsAndroid.PERMISSIONS.READ_MEDIA_IMAGES,
        PermissionsAndroid.PERMISSIONS.READ_MEDIA_VIDEO,
        PermissionsAndroid.PERMISSIONS.ACCESS_MEDIA_LOCATION,
        PermissionsAndroid.PERMISSIONS.CAMERA,
      ];
      
      const granted = await PermissionsAndroid.requestMultiple(permissions);
      return Object.values(granted).every(p => p === PermissionsAndroid.RESULTS.GRANTED);
    }
    return true;
  };

  const openCamera = async () => {
    try {
      const hasPermission = await requestPermissions();
      if (!hasPermission) {
        Alert.alert('Помилка', 'Немає дозволів');
        return;
      }

      const response = await launchCamera({
        mediaType: 'mixed',
        includeExtra: true,
      });

      if (response.assets && response.assets[0]) {
        const asset = response.assets[0];
        setSelectedImage(asset.uri || null);
        setResult(JSON.stringify({
          uri: asset.uri,
          filename: asset.fileName,
          latitude: asset.latitude,
          longitude: asset.longitude,
        }, null, 2));
      }
    } catch (error: any) {
      Alert.alert('Error', error.message);
    }
  };

  const openGallery = async () => {
    try {
      const hasPermission = await requestPermissions();
      if (!hasPermission) {
        Alert.alert('Помилка', 'Немає дозволів');
        return;
      }

      // Використовуємо старий пікер для збереження GPS
      const legacyResult = await LegacyImagePicker.openPicker({ useLegacyPicker: true });
      
      setSelectedImage(legacyResult.uri);
      setResult(JSON.stringify({
        type: legacyResult.type,
        uri: legacyResult.uri,
        filename: legacyResult.filename,
        mime: legacyResult.mime,
        latitude: legacyResult.latitude || legacyResult.exifLatitude,
        longitude: legacyResult.longitude || legacyResult.exifLongitude,
        source: legacyResult.latitude ? 'MediaStore' : (legacyResult.exifLatitude ? 'EXIF' : 'None'),
      }, null, 2));
    } catch (error: any) {
      if (error.code !== 'CANCELLED') {
        Alert.alert('Error', error.message);
      }
    }
  };

  return (
    <ScrollView 
      style={styles.container}
      contentContainerStyle={styles.contentContainer}
    >
      <Text style={styles.title}>Вибір фото/відео з GPS</Text>
      
      <View style={styles.section}>
        <Text style={styles.sectionTitle}>📷 Камера</Text>
        <Text style={styles.description}>
          Зробити фото з GPS координатами
        </Text>
        <Button title="Відкрити камеру" onPress={openCamera} />
      </View>

      <View style={styles.section}>
        <Text style={styles.sectionTitle}>🖼️ Галерея</Text>
        <Text style={styles.description}>
          Обрати фото/відео з галереї з GPS
        </Text>
        <Button title="Відкрити галерею" onPress={openGallery} />
      </View>

      {selectedImage && (
        <View style={styles.imageContainer}>
          <Image source={{uri: selectedImage}} style={styles.image} />
        </View>
      )}
      
      {result ? (
        <View style={styles.resultContainer}>
          <Text style={styles.resultTitle}>Результат:</Text>
          <ScrollView style={styles.resultScroll} nestedScrollEnabled>
            <Text style={styles.resultText} selectable>{result}</Text>
          </ScrollView>
        </View>
      ) : null}
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    backgroundColor: '#fff',
  },
  contentContainer: {
    padding: 20,
    paddingTop: 60,
    paddingBottom: 40,
  },
  title: {
    fontSize: 24,
    fontWeight: 'bold',
    marginBottom: 30,
    textAlign: 'center',
  },
  section: {
    marginBottom: 25,
    padding: 20,
    backgroundColor: '#f8f8f8',
    borderRadius: 12,
  },
  sectionTitle: {
    fontSize: 18,
    fontWeight: 'bold',
    marginBottom: 8,
  },
  description: {
    fontSize: 14,
    color: '#666',
    marginBottom: 15,
  },
  imageContainer: {
    marginTop: 20,
    marginBottom: 20,
  },
  image: {
    width: '100%',
    height: 250,
    borderRadius: 12,
  },
  resultContainer: {
    marginTop: 20,
    marginBottom: 30,
    padding: 15,
    backgroundColor: '#f5f5f5',
    borderRadius: 12,
    maxHeight: 300,
  },
  resultTitle: {
    fontSize: 16,
    fontWeight: 'bold',
    marginBottom: 10,
  },
  resultScroll: {
    maxHeight: 250,
  },
  resultText: {
    fontSize: 12,
    fontFamily: 'monospace',
    lineHeight: 18,
  },
});
