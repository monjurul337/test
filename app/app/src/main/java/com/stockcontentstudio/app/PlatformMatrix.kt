package com.stockcontentstudio.app

data class StockPlatform(val id: String, val name: String)
data class StockContentType(val id: String, val label: String, val extensions: Set<String>, val supported: Set<String>)

object PlatformMatrix {
    val platforms = listOf(
        StockPlatform("adobe", "Adobe Stock"),
        StockPlatform("shutterstock", "Shutterstock"),
        StockPlatform("pond5", "Pond5"),
        StockPlatform("freepik", "Freepik"),
        StockPlatform("vecteezy", "Vecteezy"),
    )

    val contentTypes = listOf(
        StockContentType("PHOTO", "Photo / Image", setOf("jpg", "jpeg", "png", "webp", "tif", "tiff"), setOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy")),
        StockContentType("VECTOR", "Vector", setOf("eps", "svg", "ai"), setOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy")),
        StockContentType("PSD", "PSD Template", setOf("psd"), setOf("pond5", "freepik", "vecteezy")),
        StockContentType("VIDEO", "Video / 4K", setOf("mp4", "mov", "avi", "webm"), setOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy")),
        StockContentType("MOTION", "Motion / Loop", setOf("mp4", "mov", "aep"), setOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy")),
        StockContentType("AUDIO", "Audio / SFX", setOf("wav", "mp3", "aiff", "flac"), setOf("pond5")),
    )

    val aiBlocked = setOf("shutterstock", "pond5")

    fun allowedPlatforms(contentTypeId: String, isAi: Boolean): Set<String> {
        val base = (contentTypes.firstOrNull { it.id == contentTypeId } ?: contentTypes.first()).supported.toMutableSet()
        if (isAi) base.removeAll(aiBlocked)
        base.remove("vecteezy") // Paused until upload HAR is provided
        return base
    }

    fun detectType(fileName: String): String {
        val ext = fileName.substringAfterLast('.', "").lowercase()
        return contentTypes.firstOrNull { ext in it.extensions }?.id ?: "VIDEO"
    }
}
