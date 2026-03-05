package com.awesomeproject

import android.app.Activity
import android.content.Intent
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.provider.MediaStore
import androidx.exifinterface.media.ExifInterface
import com.facebook.react.bridge.*
import com.facebook.react.module.annotations.ReactModule

@ReactModule(name = LegacyImagePickerModule.NAME)
class LegacyImagePickerModule(reactContext: ReactApplicationContext) :
    ReactContextBaseJavaModule(reactContext), ActivityEventListener {

    companion object {
        const val NAME = "LegacyImagePicker"
        const val PICK_IMAGE_REQUEST = 1001
    }

    private var pickerPromise: Promise? = null

    init {
        reactContext.addActivityEventListener(this)
    }

    override fun getName(): String = NAME

    @ReactMethod
    fun openPicker(options: ReadableMap, promise: Promise) {
        val activity = reactApplicationContext.currentActivity
        if (activity == null) {
            promise.reject("NO_ACTIVITY", "Activity doesn't exist")
            return
        }

        pickerPromise = promise
        
        // Завжди використовуємо GET_CONTENT - він зберігає GPS для відео
        val getContentIntent = Intent(Intent.ACTION_GET_CONTENT).apply {
            type = "*/*"
            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("image/*", "video/*"))
            addCategory(Intent.CATEGORY_OPENABLE)
        }
        
        activity.startActivityForResult(getContentIntent, PICK_IMAGE_REQUEST)
    }

    @ReactMethod
    fun addListener(eventName: String) {}

    @ReactMethod
    fun removeListeners(count: Int) {}

    override fun onActivityResult(activity: Activity, requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == PICK_IMAGE_REQUEST) {
            if (resultCode == Activity.RESULT_OK && data != null) {
                val uri = data.data
                if (uri != null) {
                    try {
                        val result = getImageData(uri)
                        pickerPromise?.resolve(result)
                    } catch (e: Exception) {
                        pickerPromise?.reject("ERROR", e.message, e)
                    }
                } else {
                    pickerPromise?.reject("NO_URI", "No URI returned")
                }
            } else {
                pickerPromise?.reject("CANCELLED", "User cancelled")
            }
            pickerPromise = null
        }
    }

    override fun onNewIntent(intent: Intent) {}

    private fun getImageData(uri: Uri): WritableMap {
        val result = Arguments.createMap()
        val contentResolver = reactApplicationContext.contentResolver

        // Визначаємо тип медіа
        val mimeType = contentResolver.getType(uri)
        val isVideo = mimeType?.startsWith("video/") == true

        // Вибираємо правильну таблицю MediaStore
        val projection = if (isVideo) {
            arrayOf(
                MediaStore.Video.Media.DATA,
                MediaStore.Video.Media.DISPLAY_NAME,
                MediaStore.Video.Media.MIME_TYPE,
                MediaStore.Video.Media.LATITUDE,
                MediaStore.Video.Media.LONGITUDE
            )
        } else {
            arrayOf(
                MediaStore.Images.Media.DATA,
                MediaStore.Images.Media.DISPLAY_NAME,
                MediaStore.Images.Media.MIME_TYPE,
                MediaStore.Images.Media.LATITUDE,
                MediaStore.Images.Media.LONGITUDE
            )
        }

        contentResolver.query(uri, projection, null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val pathIndex = cursor.getColumnIndex(
                    if (isVideo) MediaStore.Video.Media.DATA else MediaStore.Images.Media.DATA
                )
                val nameIndex = cursor.getColumnIndex(
                    if (isVideo) MediaStore.Video.Media.DISPLAY_NAME else MediaStore.Images.Media.DISPLAY_NAME
                )
                val mimeIndex = cursor.getColumnIndex(
                    if (isVideo) MediaStore.Video.Media.MIME_TYPE else MediaStore.Images.Media.MIME_TYPE
                )
                val latIndex = cursor.getColumnIndex(
                    if (isVideo) MediaStore.Video.Media.LATITUDE else MediaStore.Images.Media.LATITUDE
                )
                val lonIndex = cursor.getColumnIndex(
                    if (isVideo) MediaStore.Video.Media.LONGITUDE else MediaStore.Images.Media.LONGITUDE
                )

                if (pathIndex >= 0) result.putString("path", cursor.getString(pathIndex))
                if (nameIndex >= 0) result.putString("filename", cursor.getString(nameIndex))
                if (mimeIndex >= 0) result.putString("mime", cursor.getString(mimeIndex))

                // GPS з MediaStore
                if (latIndex >= 0 && !cursor.isNull(latIndex)) {
                    result.putDouble("latitude", cursor.getDouble(latIndex))
                }
                if (lonIndex >= 0 && !cursor.isNull(lonIndex)) {
                    result.putDouble("longitude", cursor.getDouble(lonIndex))
                }
            }
        }

        // Читаємо EXIF (тільки для фото)
        if (!isVideo) {
            try {
                contentResolver.openInputStream(uri)?.use { inputStream ->
                    val exif = ExifInterface(inputStream)
                    val latLong = FloatArray(2)
                    if (exif.getLatLong(latLong)) {
                        result.putDouble("exifLatitude", latLong[0].toDouble())
                        result.putDouble("exifLongitude", latLong[1].toDouble())
                    }
                }
            } catch (e: Exception) {
                result.putString("exifError", e.message)
            }
        } else {
            // Читаємо метадані відео через MediaMetadataRetriever
            try {
                val retriever = MediaMetadataRetriever()
                retriever.setDataSource(reactApplicationContext, uri)
                
                val location = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_LOCATION)
                if (location != null) {
                    android.util.Log.d("LegacyImagePicker", "Video location string: $location")
                    // Формат: "+37.5090+127.0620/" або "37.5090N127.0620E/"
                    val coords = parseVideoLocation(location)
                    if (coords != null) {
                        result.putDouble("videoLatitude", coords.first)
                        result.putDouble("videoLongitude", coords.second)
                    }
                    result.putString("videoLocationRaw", location)
                }
                retriever.release()
            } catch (e: Exception) {
                result.putString("videoMetadataError", e.message)
            }
        }

        result.putString("uri", uri.toString())
        result.putString("type", if (isVideo) "video" else "image")
        return result
    }

    private fun parseVideoLocation(location: String): Pair<Double, Double>? {
        try {
            // Формат: "+37.5090+127.0620/" або "37.5090N127.0620E/"
            val cleaned = location.replace("/", "").trim()
            
            // Спроба парсингу формату з +/-
            val regex = "([+-]?\\d+\\.\\d+)([+-]?\\d+\\.\\d+)".toRegex()
            val match = regex.find(cleaned)
            if (match != null) {
                val lat = match.groupValues[1].toDouble()
                val lon = match.groupValues[2].toDouble()
                return Pair(lat, lon)
            }
        } catch (e: Exception) {
            // Ігноруємо помилки парсингу
        }
        return null
    }
}
