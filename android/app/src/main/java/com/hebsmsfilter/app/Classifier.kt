package com.hebsmsfilter.app

import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.exp
import kotlin.math.sqrt

/** אותו חישוב כמו model/train.py ו-ios/Shared/Classifier.swift. */
class Classifier private constructor(private val data: ByteBuffer) {
    private val count = data.getInt(4)
    val threshold = data.getFloat(8).toDouble()
    private val intercept = data.getFloat(12).toDouble()

    fun isSpam(text: String) = probability(text) >= threshold

    fun probability(text: String): Double {
        val counts = HashMap<Int, Int>()
        for (word in anonymize(text).lowercase().split(' ').filter { it.isNotEmpty() }) {
            val points = " $word ".codePoints().toArray()
            for (n in 2..4) {
                var start = 0
                do {
                    var hash = -3750763034362895579L // FNV-1a offset basis
                    for (i in start until minOf(start + n, points.size)) {
                        for (byte in String(Character.toChars(points[i])).toByteArray()) {
                            hash = (hash xor (byte.toLong() and 0xff)) * 0x100000001B3L
                        }
                    }
                    val index = find(hash)
                    if (index >= 0) counts[index] = (counts[index] ?: 0) + 1
                    start++
                } while (start + n <= points.size)
                if (points.size <= n) break
            }
        }
        var norm = 0.0
        var dot = 0.0
        for ((index, tf) in counts) {
            val value = tf * data.getFloat(16 + count * 8 + index * 4).toDouble()
            norm += value * value
            dot += value * data.getFloat(16 + count * 12 + index * 4)
        }
        val z = intercept + if (norm > 0) dot / sqrt(norm) else 0.0
        return 1 / (1 + exp(-z))
    }

    private fun find(hash: Long): Int {
        var low = 0
        var high = count - 1
        while (low <= high) {
            val mid = (low + high) ushr 1
            val order = java.lang.Long.compareUnsigned(data.getLong(16 + mid * 8), hash)
            if (order == 0) return mid
            if (order < 0) low = mid + 1 else high = mid - 1
        }
        return -1
    }

    companion object {
        /** מחזיר null אם הקובץ פגום */
        fun from(bytes: ByteArray): Classifier? {
            if (bytes.size < 16 || String(bytes, 0, 4) != "SMS1") return null
            val data = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
            val count = data.getInt(4)
            return if (count > 0 && bytes.size.toLong() == 16L + count * 16L) Classifier(data) else null
        }

        // \w, ‏\d, ‏\s ו-\b מוגדרים במפורש, כדי שיתנהגו כמו ב-Python
        private const val W = "\\p{L}\\p{N}_"
        private const val D = "\\p{Nd}"
        private const val S = "\\s\\p{Z}"
        private val spaces = Regex("[$S]+")
        private val email = Regex("[$W.+-]+@[$W-]+(?:\\.[$W-]+)+")
        private val link = Regex(
            "<URL:[^>]*>|(?:https?://|www\\.)[^$S<>\"']+|(?<![a-z0-9])(?:[a-z0-9][a-z0-9-]*\\.)+" +
                "(?:com|net|org|info|co\\.il|org\\.il|gov\\.il|ly|me|io|xyz|top|link)(?![$W])(?:/[^$S<>\"']*)?",
            RegexOption.IGNORE_CASE,
        )
        private val phone = Regex("(?<![$D])(?:\\+?972[-$S]?|0)(?:[23489]|[57][$D])(?:[-$S]?[$D]){7}(?![$D])")
        private val code = Regex(
            "((?:קוד|אסמכת[אה]|אישור|סידורי|הזמנה|משלוח)[^$D\\n<.!?]{0,20}?)(?<![A-Za-z0-9])(?=[A-Za-z-]*[$D])" +
                "[A-Za-z0-9-]{3,}(?![A-Za-z0-9]|[,.][$D]|[$S]*(?:₪|ש\"ח|ש״ח))",
        )
        private val number = Regex("(<[^>]*>)|[$D]+(?:[-,.:/][$D]+)*")
        private val scheme = Regex("^https?://", RegexOption.IGNORE_CASE)

        fun anonymize(raw: String): String {
            var text = raw.split(spaces).filter { it.isNotEmpty() }.joinToString(" ")
            text = email.replace(text) { "<EMAIL>" }
            text = link.replace(text) { match ->
                if (match.value.startsWith("<")) return@replace match.value
                val host = match.value.replace(scheme, "").takeWhile { it !in "/?#" }
                    .trimEnd('.', ',', '!', ':', ';', ')').lowercase()
                "<URL:${host.substringAfterLast('@')}>"
            }
            text = phone.replace(text) { "<PHONE>" }
            text = code.replace(text) { it.groupValues[1] + "XX" }
            return number.replace(text) { if (it.groups[1] != null) it.value else "XX" }
        }
    }
}
