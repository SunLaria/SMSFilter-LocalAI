package com.hebsmsfilter.app

import android.content.Context
import java.io.File

/** המודל שהורד, ואם אין או שהוא פגום: המודל שנבנה עם האפליקציה. */
object ModelStore {
    const val BASE_URL = "https://raw.githubusercontent.com/SunLaria/SMSFilter-LocalAI/main/ios/Shared"

    fun downloaded(context: Context) = File(context.filesDir, "model.bin")

    fun bytes(context: Context): ByteArray {
        val file = downloaded(context)
        if (file.exists()) {
            val bytes = file.readBytes()
            if (Classifier.from(bytes) != null) return bytes
        }
        return context.assets.open("model.bin").use { it.readBytes() }
    }

    fun load(context: Context) = Classifier.from(bytes(context))
}
