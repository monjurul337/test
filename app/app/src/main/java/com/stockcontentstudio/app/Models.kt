package com.stockcontentstudio.app

import android.content.Context
import androidx.compose.ui.graphics.Color
import java.io.ByteArrayInputStream
import java.util.zip.ZipInputStream
import org.json.JSONArray
import org.json.JSONObject

data class PlatformInfo(
    val id: String,
    val name: String,
    val shortCode: String,
    val color: Color,
    val threshold: Double,
    val harPending: Boolean = false
)

data class ContentTypeInfo(
    val id: String,
    val label: String,
    val queueNode: String,
    val supported: Set<String>
)

data class QueueItem(
    val id: String,
    val queueNode: String,
    val fileName: String,
    val fileUrl: String,
    val r2Key: String,
    val previewUrl: String,
    val thumbUrl: String,
    val title: String,
    val description: String,
    val keywords: List<String>,
    val contentType: String,
    val status: String,
    val targets: List<String>,
    val isAI: Boolean,
    val autoConvertVector: Boolean,
    val pinned: Boolean,
    val scheduledDate: String = "",
    val retryCount: Int,
    val createdAt: Long,
    val fileFormat: String = "",
    val fileSize: String = "",
    val siteStatuses: Map<String, String> = emptyMap(),
    val siteErrors: Map<String, String> = emptyMap()
)

data class SiteEarning(
    val id: String,
    val name: String,
    val available: Double,
    val month: Double,
    val total: Double,
    val downloads: Int,
    val threshold: Double,
    val synced: Boolean,
    val updatedAt: String = ""
)

data class SaleItem(
    val title: String,
    val platform: String,
    val amount: Double,
    val date: String,
    val count: Int = 1
)

data class DailyPoint(
    val date: String,
    val label: String,
    val adobe: Double,
    val shutterstock: Double,
    val pond5: Double,
    val freepik: Double,
    val vecteezy: Double,
    val istock: Double
) {
    fun total(): Double = adobe + shutterstock + pond5 + freepik + vecteezy + istock
}


data class ContentSplit(
    val type: String,
    val amount: Double,
    val downloads: Int
)

data class PortfolioItem(
    val platform: String,
    val status: String,
    val title: String,
    val mediaType: String,
    val reason: String
)

data class PayoutItem(
    val platform: String,
    val date: String,
    val amount: Double,
    val status: String,
    val method: String
)

data class VpnProfileItem(
    val id: String,
    val name: String,
    val protocol: String,
    val config: String
)

data class VpnLastTest(
    val ok: Boolean,
    val ip: String,
    val country: String,
    val mode: String,
    val testedAt: String
)

data class GhRun(
    val id: Long,
    val name: String,
    val status: String,
    val conclusion: String,
    val createdAt: String,
    val htmlUrl: String
)

data class ArchiveEntryPair(
    val mainName: String,
    val mainBytes: ByteArray,
    val contentType: String,
    val previewName: String? = null,
    val previewBytes: ByteArray? = null
)

data class AccountProfile(
    val id: String,
    val name: String,
    val firebaseUrl: String,
    val firebaseSecret: String = "",
    val r2Folder: String = "",
    val uploadWorkflow: String = "main.yml",
    val earningsWorkflow: String = "stock-earnings.yml",
    val defaultSites: List<String> = listOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy", "istock"),
    val ghRepo: String = ""
)

object DefaultAccounts {
    val list = listOf(
        AccountProfile(
            id = "acc1",
            name = "Main Studio",
            firebaseUrl = "https://stock-automation-99ed7-default-rtdb.firebaseio.com",
            r2Folder = "",
            uploadWorkflow = "main.yml",
            earningsWorkflow = "stock-earnings.yml"
        )
    )
}

data class AppSettings(
    val firebaseUrl: String = "https://stock-automation-99ed7-default-rtdb.firebaseio.com",
    val firebaseSecret: String = "",
    val r2WorkerUrl: String = "https://stock.graphics21-bd.workers.dev",
    val r2AuthToken: String = "",
    val r2Folder: String = "",
    val uploadWorkflow: String = "main.yml",
    val earningsWorkflow: String = "stock-earnings.yml",
    val activeAccountId: String = "acc1",
    val geminiApiKey: String = "",
    val ghRepo: String = "",
    val ghBranch: String = "main",
    val ghToken: String = "",
    val darkMode: Boolean = false
)

object AppCatalog {
    val platforms = listOf(
        PlatformInfo("adobe", "Adobe Stock", "Ad", Color(0xFFFF3366), 25.0),
        PlatformInfo("shutterstock", "Shutterstock", "SS", Color(0xFFEE2B24), 35.0),
        PlatformInfo("pond5", "Pond5", "P5", Color(0xFF7C3AED), 25.0),
        PlatformInfo("freepik", "Freepik", "FP", Color(0xFF0EA5E9), 25.0),
        PlatformInfo("vecteezy", "Vecteezy", "VZ", Color(0xFFF59E0B), 25.0, harPending = true),
        PlatformInfo("istock", "iStock", "iS", Color(0xFF00875A), 100.0, harPending = true),
    )

    val contentTypes = listOf(
        ContentTypeInfo("VECTOR", "Vector", "sftpQueue", setOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy", "istock")),
        ContentTypeInfo("PHOTO", "Photo", "sftpQueue", setOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy", "istock")),
        ContentTypeInfo("VIDEO", "Video", "sftpQueue", setOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy", "istock")),
        ContentTypeInfo("PSD", "PSD", "sftpQueue", setOf("pond5", "freepik", "vecteezy")),
        ContentTypeInfo("MOTION", "Motion", "sftpQueue", setOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy", "istock")),
        ContentTypeInfo("AUDIO", "Audio", "sftpQueue", setOf("pond5")),
    )

    val secretKeys = listOf(
        "FIREBASE_URL", "FIREBASE_SECRET", "R2_WORKER_URL", "R2_AUTH_TOKEN",
        "TG_BOT_TOKEN", "TG_CHAT_ID", "GEMINI_API_KEY",
        "ADOBE_EMAIL", "ADOBE_PASSWORD", "ADOBE_GMAIL_USER", "ADOBE_GMAIL_PASS",
        "SHUTTERSTOCK_USER", "SHUTTERSTOCK_PASSWORD",
        "POND5_USER", "POND5_PASSWORD",
        "FREEPIK_EMAIL", "FREEPIK_PASSWORD",
        "VECTEEZY_EMAIL", "VECTEEZY_PASSWORD",
        "ISTOCK_EMAIL", "ISTOCK_PASSWORD"
    )

    val allQueueNodes = listOf("stockQueue", "sftpQueue", "vectorQueue", "photoQueue", "videoQueue", "psdQueue", "motionQueue", "audioQueue", "uploadQueue")
    val aiBlockedPlatforms = setOf("shutterstock", "pond5", "istock")
    val pausedPlatforms = setOf("vecteezy", "istock")

    val defaultFormatRules = mapOf(
        "shutterstock_VECTOR" to false,
        "freepik_VIDEO" to false,
        "freepik_MOTION" to false,
    )

    val bannedTerms = setOf(
        "adobe", "shutterstock", "freepik", "vecteezy", "pond5", "istock", "istockphoto", "getty", "getty images",
        "eps", "eps10", "svg", "ai", "psd", "jpg", "jpeg", "png", "mp4", "4k", "hd",
        "royalty free", "royalty-free", "copyright", "copyright free", "trademark", "vector file",
        "nike", "adidas", "apple", "iphone", "samsung", "google", "facebook", "instagram", "tiktok", "disney", "marvel"
    )

    fun isFormatPaused(siteId: String, contentType: String, rules: Map<String, Boolean>): Boolean {
        val s = siteId.lowercase()
        val ct = contentType.uppercase()
        if (rules["${s}_${ct}"] == false) return true
        if (s == "freepik" && ct == "MOTION" && rules["freepik_VIDEO"] == false) return true
        return false
    }

    fun getAllowedPlatforms(
        contentType: String,
        isAi: Boolean,
        lockedSites: Set<String>,
        formatRules: Map<String, Boolean>
    ): Set<String> {
        val info = contentTypes.firstOrNull { it.id.equals(contentType, ignoreCase = true) } ?: contentTypes.first()
        val out = info.supported.toMutableSet()
        if (isAi) out.removeAll(aiBlockedPlatforms)
        out.removeAll(pausedPlatforms)
        out.removeAll(lockedSites)
        out.removeAll { isFormatPaused(it, contentType, formatRules) }
        return out
    }

    fun sanitizeKeywords(raw: List<String>): List<String> {
        val seen = LinkedHashSet<String>()
        for (k in raw) {
            val clean = k.trim().lowercase()
            if (clean.length >= 2 && clean !in bannedTerms) {
                seen.add(clean)
            }
            if (seen.size >= 40) break
        }
        return seen.toList()
    }

    fun seoScore(title: String, keywords: List<String>): Int {
        var score = 0
        val tLen = title.trim().length
        if (tLen in 35..120) score += 35 else if (tLen in 15..160) score += 22 else if (tLen > 0) score += 10
        val kwCount = keywords.size
        score += when {
            kwCount >= 35 -> 45
            kwCount >= 20 -> 35
            kwCount >= 10 -> 22
            kwCount >= 5 -> 12
            else -> 0
        }
        val hasBanned = keywords.any { it.lowercase() in bannedTerms }
        if (!hasBanned && kwCount > 0) score += 20
        return score.coerceIn(0, 100)
    }

    fun detectContentType(fileName: String): String {
        val ext = fileName.substringAfterLast('.', "").lowercase()
        return when (ext) {
            "eps", "svg", "ai" -> "VECTOR"
            "mp4", "mov", "avi", "webm" -> "VIDEO"
            "psd" -> "PSD"
            "mp3", "wav", "aiff", "flac" -> "AUDIO"
            else -> "PHOTO"
        }
    }


    fun buildMicrostockCsv(items: List<QueueItem>): String {
        val sb = StringBuilder("Filename,Title,Description,Keywords,ContentType,Status\n")
        for (q in items) {
            fun qEsc(v: String) = "\"" + v.replace("\"", "\"\"") + "\""
            sb.append(qEsc(q.fileName)).append(",")
                .append(qEsc(q.title)).append(",")
                .append(qEsc(q.description.ifBlank { q.title })).append(",")
                .append(qEsc(q.keywords.joinToString(", "))).append(",")
                .append(qEsc(q.contentType)).append(",")
                .append(qEsc(q.status)).append("\n")
        }
        return sb.toString()
    }

    fun formatTimeAgo(raw: String): String {
        val s = raw.trim()
        if (s.isEmpty() || s == "null") return "Live"
        val ms = s.toLongOrNull()?.let { if (it > 1_000_000_000_000L) it else it * 1000L }
            ?: runCatching { java.time.Instant.parse(s).toEpochMilli() }.getOrNull()
            ?: runCatching { java.time.OffsetDateTime.parse(s).toInstant().toEpochMilli() }.getOrNull()
            ?: return "Live"
        val diffSec = ((System.currentTimeMillis() - ms) / 1000L).coerceAtLeast(0L)
        return when {
            diffSec < 60L -> "Just now"
            diffSec < 3600L -> "${diffSec / 60L}m ago"
            diffSec < 86400L -> "${diffSec / 3600L}h ago"
            else -> "${diffSec / 86400L}d ago"
        }
    }

    fun formatBytes(bytes: Long): String {
        if (bytes <= 0) return ""
        val kb = bytes / 1024.0
        if (kb < 1024) return String.format(java.util.Locale.US, "%.0f KB", kb)
        return String.format(java.util.Locale.US, "%.2f MB", kb / 1024.0)
    }

    fun unpackSmartArchive(zipBytes: ByteArray): List<ArchiveEntryPair> {
        val files = mutableMapOf<String, ByteArray>()
        ZipInputStream(ByteArrayInputStream(zipBytes)).use { zis ->
            var entry = zis.nextEntry
            while (entry != null) {
                if (!entry.isDirectory) {
                    val base = entry.name.substringAfterLast('/').trim()
                    if (base.isNotEmpty() && !base.startsWith(".") && !entry.name.contains("__MACOSX")) {
                        files[base] = zis.readBytes()
                    }
                }
                entry = zis.nextEntry
            }
        }
        val byStem = mutableMapOf<String, MutableList<Pair<String, ByteArray>>>()
        files.forEach { (name, bytes) ->
            val stem = name.substringBeforeLast('.').lowercase()
            byStem.getOrPut(stem) { mutableListOf() }.add(name to bytes)
        }
        val out = mutableListOf<ArchiveEntryPair>()
        byStem.values.forEach { group ->
            val master = group.firstOrNull {
                val ext = it.first.substringAfterLast('.', "").lowercase()
                ext in setOf("eps", "ai", "svg", "psd", "mp4", "mov", "webm", "wav", "mp3", "aiff", "flac")
            }
            val img = group.firstOrNull {
                val ext = it.first.substringAfterLast('.', "").lowercase()
                ext in setOf("jpg", "jpeg", "png", "webp", "tif", "tiff")
            }
            if (master != null) {
                out.add(
                    ArchiveEntryPair(
                        mainName = master.first,
                        mainBytes = master.second,
                        contentType = detectContentType(master.first),
                        previewName = img?.first,
                        previewBytes = img?.second
                    )
                )
            } else if (img != null) {
                out.add(
                    ArchiveEntryPair(
                        mainName = img.first,
                        mainBytes = img.second,
                        contentType = "PHOTO"
                    )
                )
            }
        }
        return out
    }
}

object PrefsStore {
    private const val PREF_NAME = "automation_hub_native_prefs"

    fun loadAccounts(ctx: Context): List<AccountProfile> {
        val p = ctx.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        val raw = p.getString("accountsJson", null)
        val savedById = mutableMapOf<String, JSONObject>()
        if (!raw.isNullOrBlank()) {
            try {
                val arr = JSONArray(raw)
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    val id = o.optString("id", "").trim()
                    if (id.isNotBlank()) savedById[id] = o
                }
            } catch (_: Exception) {}
        }
        return DefaultAccounts.list.map { def ->
            val prev = savedById[def.id]
            if (prev != null) def.copy(
                ghRepo = prev.optString("ghRepo", def.ghRepo),
                firebaseSecret = prev.optString("firebaseSecret", def.firebaseSecret)
            ) else def
        }
    }

    fun saveAccounts(ctx: Context, accounts: List<AccountProfile>) {
        val arr = JSONArray()
        accounts.forEach { a ->
            arr.put(JSONObject().apply {
                put("id", a.id)
                put("name", a.name)
                put("firebaseUrl", a.firebaseUrl.trim().trimEnd('/'))
                put("firebaseSecret", a.firebaseSecret.trim())
                put("r2Folder", a.r2Folder.trim().trim('/'))
                put("uploadWorkflow", a.uploadWorkflow.trim().ifBlank { "main.yml" })
                put("earningsWorkflow", a.earningsWorkflow.trim().ifBlank { "stock-earnings.yml" })
                put("ghRepo", a.ghRepo.trim())
            })
        }
        ctx.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE).edit()
            .putString("accountsJson", arr.toString())
            .apply()
    }

    fun load(ctx: Context): AppSettings {
        val p = ctx.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        // Single-account migration: only migrate if an old install had a removed second account active.
        val main = DefaultAccounts.list.first()
        val savedActive = p.getString("activeAccountId", "acc1") ?: "acc1"
        val needsMigration = savedActive != main.id
        val savedFirebase = (p.getString("firebaseUrl", main.firebaseUrl) ?: main.firebaseUrl).trim().ifBlank { main.firebaseUrl }
        val mainRepo = loadAccounts(ctx).firstOrNull()?.ghRepo ?: ""
        val hasGhRepoKey = p.contains("ghRepo")
        val resolvedGhRepo = if (needsMigration) mainRepo else if (hasGhRepoKey) (p.getString("ghRepo", "") ?: "") else mainRepo
        return AppSettings(
            firebaseUrl = if (needsMigration) main.firebaseUrl else savedFirebase,
            firebaseSecret = if (needsMigration) "" else (p.getString("firebaseSecret", "") ?: ""),
            r2WorkerUrl = p.getString("r2WorkerUrl", "https://stock.graphics21-bd.workers.dev") ?: "https://stock.graphics21-bd.workers.dev",
            r2AuthToken = p.getString("r2AuthToken", "") ?: "",
            r2Folder = if (needsMigration) main.r2Folder else (p.getString("r2Folder", "") ?: ""),
            uploadWorkflow = if (needsMigration) main.uploadWorkflow else (p.getString("uploadWorkflow", "main.yml") ?: "main.yml"),
            earningsWorkflow = if (needsMigration) main.earningsWorkflow else (p.getString("earningsWorkflow", "stock-earnings.yml") ?: "stock-earnings.yml"),
            activeAccountId = main.id,
            geminiApiKey = p.getString("geminiApiKey", "") ?: "",
            ghRepo = resolvedGhRepo,
            ghBranch = p.getString("ghBranch", "main") ?: "main",
            ghToken = p.getString("ghToken", "") ?: "",
            darkMode = p.getBoolean("darkMode", false),
        )
    }

    fun save(ctx: Context, s: AppSettings) {
        val cleanFb = s.firebaseUrl.trim().trimEnd('/').ifBlank { DefaultAccounts.list.first().firebaseUrl }
        val cleanSecret = s.firebaseSecret.trim()
        val cleanRepo = s.ghRepo.trim()
        ctx.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE).edit()
            .putString("firebaseUrl", cleanFb)
            .putString("firebaseSecret", cleanSecret)
            .putString("r2WorkerUrl", s.r2WorkerUrl.trim().trimEnd('/'))
            .putString("r2AuthToken", s.r2AuthToken.trim())
            .putString("r2Folder", s.r2Folder.trim().trim('/'))
            .putString("uploadWorkflow", s.uploadWorkflow.trim().ifBlank { "main.yml" })
            .putString("earningsWorkflow", s.earningsWorkflow.trim().ifBlank { "stock-earnings.yml" })
            .putString("activeAccountId", "acc1")
            .putString("geminiApiKey", s.geminiApiKey.trim())
            .putString("ghRepo", cleanRepo)
            .putString("ghBranch", s.ghBranch.trim().ifEmpty { "main" })
            .putString("ghToken", s.ghToken.trim())
            .putBoolean("darkMode", s.darkMode)
            .apply()
        val updatedMain = DefaultAccounts.list.first().copy(
            firebaseUrl = cleanFb,
            firebaseSecret = cleanSecret,
            ghRepo = cleanRepo
        )
        saveAccounts(ctx, listOf(updatedMain))
    }
}
