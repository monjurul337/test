package com.stockcontentstudio.app

import android.content.Context
import androidx.compose.ui.graphics.Color
import java.io.ByteArrayInputStream
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.util.zip.ZipInputStream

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
    val retryCount: Int,
    val createdAt: Long,
    val fileFormat: String = "",
    val fileSize: String = "",
    val siteStatuses: Map<String, String> = emptyMap(),
    val siteErrors: Map<String, String> = emptyMap(),
    val scheduledDate: String = "",
    val pinnedAt: Long = 0L
)

data class SiteEarning(
    val id: String,
    val name: String,
    val available: Double,
    val month: Double,
    val total: Double,
    val downloads: Int,
    val threshold: Double,
    val synced: Boolean
)

data class SaleItem(
    val title: String,
    val platform: String,
    val amount: Double,
    val date: String,
    val count: Int = 1,
    val mediaType: String = "ASSET",
    val thumbUrl: String = "",
    val itemId: String = "",
    val country: String = "",
    val downloads: Int = 1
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

data class AppSettings(
    val firebaseUrl: String = "https://stock-automation-99ed7-default-rtdb.firebaseio.com",
    val firebaseSecret: String = "",
    val r2WorkerUrl: String = "https://stock.graphics21-bd.workers.dev",
    val r2AuthToken: String = "",
    val geminiApiKey: String = "",
    val ghRepo: String = "",
    val ghBranch: String = "main",
    val ghToken: String = "",
    val darkMode: Boolean = true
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
        ContentTypeInfo("VECTOR", "Vector", "vectorQueue", setOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy", "istock")),
        ContentTypeInfo("PHOTO", "Photo", "photoQueue", setOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy", "istock")),
        ContentTypeInfo("VIDEO", "Video", "videoQueue", setOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy", "istock")),
        ContentTypeInfo("PSD", "PSD", "psdQueue", setOf("pond5", "freepik", "vecteezy")),
        ContentTypeInfo("MOTION", "Motion", "motionQueue", setOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy", "istock")),
        ContentTypeInfo("AUDIO", "Audio", "audioQueue", setOf("pond5")),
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

    val allQueueNodes = listOf("vectorQueue", "photoQueue", "videoQueue", "psdQueue", "motionQueue", "audioQueue", "uploadQueue")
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
            if (seen.size >= 49) break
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

    fun load(ctx: Context): AppSettings {
        val p = ctx.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        return AppSettings(
            firebaseUrl = p.getString("firebaseUrl", "https://stock-automation-99ed7-default-rtdb.firebaseio.com") ?: "https://stock-automation-99ed7-default-rtdb.firebaseio.com",
            firebaseSecret = p.getString("firebaseSecret", "") ?: "",
            r2WorkerUrl = p.getString("r2WorkerUrl", "https://stock.graphics21-bd.workers.dev") ?: "https://stock.graphics21-bd.workers.dev",
            r2AuthToken = p.getString("r2AuthToken", "") ?: "",
            geminiApiKey = p.getString("geminiApiKey", "") ?: "",
            ghRepo = p.getString("ghRepo", "") ?: "",
            ghBranch = p.getString("ghBranch", "main") ?: "main",
            ghToken = p.getString("ghToken", "") ?: "",
            darkMode = p.getBoolean("darkMode", true),
        )
    }

    fun save(ctx: Context, s: AppSettings) {
        ctx.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE).edit()
            .putString("firebaseUrl", s.firebaseUrl.trim().trimEnd('/'))
            .putString("firebaseSecret", s.firebaseSecret.trim())
            .putString("r2WorkerUrl", s.r2WorkerUrl.trim().trimEnd('/'))
            .putString("r2AuthToken", s.r2AuthToken.trim())
            .putString("geminiApiKey", s.geminiApiKey.trim())
            .putString("ghRepo", s.ghRepo.trim())
            .putString("ghBranch", s.ghBranch.trim().ifEmpty { "main" })
            .putString("ghToken", s.ghToken.trim())
            .putBoolean("darkMode", s.darkMode)
            .apply()
    }
}

// ===== Seasonal calendar (ported EXACTLY from web MICROSTOCK_SEASONS) =====

data class SeasonEvent(val month: Int, val day: Int, val icon: String, val name: String, val tip: String)

data class SeasonalNote(val icon: String, val name: String, val meta: String)

data class UpcomingSeason(val event: SeasonEvent, val daysLeft: Int)

val MICROSTOCK_SEASONS = listOf(
    SeasonEvent(1, 1, "🎆", "New Year", "Fireworks, 2027 banners, resolution vectors"),
    SeasonEvent(2, 14, "❤️", "Valentine's Day", "Love cards, hearts, romantic vectors & video"),
    SeasonEvent(3, 8, "💐", "Women's Day", "Floral portraits, empowerment illustrations"),
    SeasonEvent(3, 20, "🌙", "Ramadan / Eid Season", "Islamic lanterns, crescent, Eid Mubarak cards"),
    SeasonEvent(4, 14, "🌸", "Spring & Pohela Boishakh", "Spring blossoms, festive patterns & pastel UI"),
    SeasonEvent(5, 10, "🌷", "Mother's Day", "Greeting cards, family, floral templates"),
    SeasonEvent(6, 21, "☀️", "Summer & Travel", "Beach backgrounds, summer sale flyers"),
    SeasonEvent(8, 15, "🎒", "Back to School", "Education icons, stationery, study vectors"),
    SeasonEvent(10, 31, "🎃", "Halloween", "Spooky posters, pumpkins, dark motion loops"),
    SeasonEvent(11, 27, "🏷️", "Black Friday & Cyber Monday", "Sale badges, 3D discount banners, promos"),
    SeasonEvent(12, 25, "🎄", "Christmas", "Holiday cards, winter snow, gold tree posters"),
)

/**
 * Event-day note, or the 45-days-early "Upload Now" note (microstock sweet spot),
 * or null. Mirrors web getSeasonalNoteForDate exactly (first matching season wins).
 */
fun seasonalNoteForDate(day: Int, month: Int, year: Int = LocalDate.now(ZoneId.of("Asia/Dhaka")).year): SeasonalNote? {
    val date = runCatching { LocalDate.of(year, month, day) }.getOrNull() ?: return null
    for (s in MICROSTOCK_SEASONS) {
        if (s.month == month && s.day == day) {
            return SeasonalNote(s.icon, "${s.name} (Event Day)", s.tip)
        }
        val ev = LocalDate.of(year, s.month, s.day)
        val diffDays = ChronoUnit.DAYS.between(date, ev)
        if (diffDays == 45L) {
            return SeasonalNote(s.icon, "🔥 Upload Now for ${s.name}", "45 days early · ${s.tip}")
        }
    }
    return null
}

/** Top 3 upcoming seasons sorted by days left. Mirrors web renderSeasonalRadar. */
fun nextSeasons(today: LocalDate): List<UpcomingSeason> {
    val upcoming = MICROSTOCK_SEASONS.map { s ->
        var ev = LocalDate.of(today.year, s.month, s.day)
        if (ev.isBefore(today)) ev = ev.plusYears(1)
        UpcomingSeason(s, ChronoUnit.DAYS.between(today, ev).toInt())
    }
    return upcoming.sortedBy { it.daysLeft }.take(3)
}

/**
 * Pending items only. Honours item.scheduledDate (yyyy-MM-dd prefix) first,
 * then pinned items sorted by pinnedAt first, then the rest, auto-distributed
 * into dailyLimit slots/day starting dhakaTodayIso. Same algorithm as web buildScheduleMap.
 */
fun buildScheduleMap(items: List<QueueItem>, dailyLimit: Int, dhakaTodayIso: String): Map<String, List<QueueItem>> {
    val map = mutableMapOf<String, MutableList<QueueItem>>()
    val dateRe = Regex("""^\d{4}-\d{2}-\d{2}$""")
    val pinnedPriority = mutableListOf<QueueItem>()
    val unpinned = mutableListOf<QueueItem>()
    for (it in items.filter { it.status == "pending" }) {
        val sd = it.scheduledDate.take(10)
        if (sd.matches(dateRe)) {
            map.getOrPut(sd) { mutableListOf() }.add(it)
        } else if (it.pinned) {
            pinnedPriority.add(it)
        } else {
            unpinned.add(it)
        }
    }
    pinnedPriority.sortBy { it.pinnedAt }
    val ordered = pinnedPriority + unpinned
    var cursor = runCatching { LocalDate.parse(dhakaTodayIso) }.getOrNull()
        ?: LocalDate.now(ZoneId.of("Asia/Dhaka"))
    val limit = dailyLimit.coerceAtLeast(1)
    for (entry in ordered) {
        while ((map[cursor.toString()]?.size ?: 0) >= limit) cursor = cursor.plusDays(1)
        map.getOrPut(cursor.toString()) { mutableListOf() }.add(entry)
    }
    return map
}

/** CSV export for the queue. Quotes are doubled per CSV rules; every field is quoted. */
fun buildQueueCsv(items: List<QueueItem>): String {
    fun esc(s: String) = "\"" + s.replace("\"", "\"\"") + "\""
    val rows = mutableListOf("fileName,title,contentType,status,targets,keywords,createdAt")
    for (it in items) {
        val fields = listOf(
            it.fileName, it.title, it.contentType, it.status,
            it.targets.joinToString(", "), it.keywords.joinToString(", "),
            it.createdAt.toString()
        )
        rows.add(fields.joinToString(",") { f -> esc(f) })
    }
    return rows.joinToString("\n")
}

// ===== Earnings extras (payments / content-type split / portfolio) =====

data class PaymentItem(val platform: String, val date: String, val amount: Double, val status: String)

data class PortfolioItem(
    val platform: String,
    val status: String,
    val title: String,
    val id: String,
    val mediaType: String,
    val thumbUrl: String,
    val reason: String
)

// ===== VPN profiles + live test (web parity) =====

data class VpnProfile(
    val id: String,
    val name: String,
    val type: String = "openvpn",
    val config: String = "",
    val username: String = "",
    val password: String = "",
    val extra: String = ""
)

data class IpInfo(val ip: String = "", val city: String = "", val country: String = "") {
    fun display(): String {
        val loc = listOf(city, country).filter { it.isNotBlank() }.joinToString(", ")
        return (ip.ifBlank { "--" }) + if (loc.isNotBlank()) " ($loc)" else ""
    }
}

data class VpnTestResult(
    val status: String = "",
    val stage: String = "",
    val at: Long = 0L,
    val profileName: String = "",
    val profileId: String = "",
    val ipBefore: IpInfo? = null,
    val ipAfter: IpInfo? = null,
    val message: String = "",
    val durationMs: Long = 0L,
    val runUrl: String = "",
    val logTail: String = ""
)

data class VpnState(
    val mode: String = "direct",
    val keepProxy: Boolean = false,
    val activeProfileId: String = "",
    val profiles: List<VpnProfile> = emptyList(),
    val lastTest: VpnTestResult? = null,
    val proxyProtocol: String = "",
    val proxyHost: String = "",
    val proxyPort: String = "",
    val proxyServer: String = "",
    val proxyUser: String = "",
    val proxyPass: String = ""
)

data class VpnChip(val text: String, val kind: String) // kind: ok | err | warn | type
data class VpnNote(val text: String, val kind: String) // kind: warn | err

data class VpnConfigInfo(
    val empty: Boolean,
    val type: String, // wireguard | openvpn | unknown
    val chips: List<VpnChip>,
    val notes: List<VpnNote>,
    val endpoint: String?,
    val needsAuth: Boolean
)

private val WG_KEY_RE = Regex("""^[A-Za-z0-9+/]{42,43}=$""")

/** Port of web vpnInspectConfig: detects type, endpoint and 44-char base64 key validity. */
fun inspectVpnConfig(raw: String): VpnConfigInfo {
    val txt = raw.replace("\r\n", "\n").replace("\r", "\n").trim()
    if (txt.isEmpty()) return VpnConfigInfo(true, "unknown", emptyList(), emptyList(), null, false)
    val isWg = Regex("""^\s*\[Interface\]""", RegexOption.MULTILINE).containsMatchIn(txt) ||
        Regex("""^\s*\[Peer\]""", RegexOption.MULTILINE).containsMatchIn(txt) ||
        Regex("""^\s*PrivateKey\s*=""", RegexOption.MULTILINE).containsMatchIn(txt)
    val isOvpn = Regex("""^\s*(remote|client|dev\s+tun|proto\s+(udp|tcp))""", RegexOption.MULTILINE).containsMatchIn(txt)
    val type = when {
        isWg -> "wireguard"
        isOvpn -> "openvpn"
        else -> "unknown"
    }
    val chips = mutableListOf<VpnChip>()
    val notes = mutableListOf<VpnNote>()
    var endpoint: String? = null
    var needsAuth = false
    if (type == "wireguard") {
        chips.add(VpnChip("WireGuard", "type"))
        endpoint = Regex("""^\s*Endpoint\s*=\s*([^\s#]+)""", RegexOption.MULTILINE).find(txt)?.groupValues?.getOrNull(1)
        if (endpoint != null) chips.add(VpnChip(endpoint, "ok"))
        else notes.add(VpnNote("No endpoint found", "warn"))
        for (k in listOf("PrivateKey", "PublicKey", "PresharedKey")) {
            val m = Regex("""^\s*""" + k + """\s*=\s*([^\s#]+)""", RegexOption.MULTILINE).find(txt)
            if (m == null) {
                if (k != "PresharedKey") notes.add(VpnNote("Missing $k", "warn"))
                continue
            }
            val v = m.groupValues[1].trim().trim('"', '\'')
            val ok = WG_KEY_RE.matches(v) && v.length == 44
            if (ok) chips.add(VpnChip("$k OK", "ok")) else {
                chips.add(VpnChip("$k INVALID (${v.length})", "err"))
                notes.add(VpnNote("$k is invalid (length ${v.length}, must be 44-char Base64 key).", "err"))
            }
        }
        if (Regex("""AllowedIPs\s*=.*0\.0\.0\.0/0""", RegexOption.IGNORE_CASE).containsMatchIn(txt)) {
            chips.add(VpnChip("Full Tunnel", "ok"))
        }
    } else if (type == "openvpn") {
        chips.add(VpnChip("OpenVPN", "type"))
        val rem = Regex("""^\s*remote\s+(\S+(?:\s+\d+)?)""", RegexOption.MULTILINE).find(txt)?.groupValues?.getOrNull(1)
        if (rem != null) {
            endpoint = rem
            chips.add(VpnChip(rem, "ok"))
        } else {
            notes.add(VpnNote("No endpoint found", "warn"))
        }
        if (Regex("""^\s*auth-user-pass\b""", RegexOption.MULTILINE).containsMatchIn(txt)) {
            chips.add(VpnChip("Needs Login", "warn"))
            needsAuth = true
        }
        if (Regex("""<ca>[\s\S]*?</ca>""", RegexOption.IGNORE_CASE).containsMatchIn(txt)) {
            chips.add(VpnChip("Inline CA", "ok"))
        }
    } else {
        chips.add(VpnChip("Unrecognized config", "warn"))
    }
    return VpnConfigInfo(false, type, chips, notes, endpoint, needsAuth)
}

data class ParsedProxy(
    val protocol: String,
    val host: String,
    val port: String,
    val username: String,
    val password: String
)

/**
 * Port of web vpnParseQuickProxy. Accepts "host:port:user:pass",
 * "user:pass@host:port", "host:port", optionally with a protocol prefix.
 * Returns null when host/port cannot be detected.
 */
fun parseProxyQuick(raw: String, currentProtocol: String = "http"): ParsedProxy? {
    var s = raw.trim()
    if (s.isEmpty()) return null
    var protocol = currentProtocol.lowercase()
    val protoM = Regex("""^(https?|socks5h?)://""", RegexOption.IGNORE_CASE).find(s)
    if (protoM != null) {
        protocol = protoM.groupValues[1].lowercase().replace("socks5h", "socks5")
        s = s.substring(protoM.value.length)
    }
    s = s.trimEnd('/')
    var host = ""
    var port = ""
    var username = ""
    var password = ""
    if (s.contains("@")) {
        val parts = s.split("@", limit = 2)
        val auth = parts[0]
        val hp = parts.getOrNull(1) ?: ""
        val ai = auth.indexOf(":")
        if (ai >= 0) {
            username = auth.substring(0, ai)
            password = auth.substring(ai + 1)
        } else {
            username = auth
        }
        val hpParts = hp.split(":")
        host = hpParts.getOrNull(0) ?: ""
        port = hpParts.getOrNull(1) ?: ""
    } else {
        val parts = s.split(":")
        when {
            parts.size >= 4 -> {
                host = parts[0]
                port = parts[1]
                username = parts[2]
                password = parts.drop(3).joinToString(":")
            }
            parts.size == 2 -> {
                host = parts[0]
                port = parts[1]
            }
            else -> return null
        }
    }
    if (host.isBlank() || port.isBlank()) return null
    return ParsedProxy(protocol, host.trim(), port.trim(), username.trim(), password.trim())
}
