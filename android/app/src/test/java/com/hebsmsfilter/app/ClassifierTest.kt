package com.hebsmsfilter.app

import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

class ClassifierTest {
    @Test
    fun matchesPython() {
        val classifier = Classifier.from(File("../../ios/Shared/model.bin").readBytes())!!
        val vectors = JSONArray(File("../../ios/Test/vectors.json").readText())
        for (i in 0 until vectors.length()) {
            val vector = vectors.getJSONObject(i)
            val text = vector.getString("text")
            assertEquals(vector.getString("clean"), Classifier.anonymize(text))
            assertEquals(text, vector.getDouble("p"), classifier.probability(text), 0.001)
        }
    }
}
