package com.stockcontentstudio.app

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import android.util.Base64
import com.goterl.lazysodium.LazySodiumAndroid
import com.goterl.lazysodium.SodiumAndroid
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.net.URLEncoder

data class QueueRow(val id: String, val title: String, val fileName: String, val contentType: String, val status: String, val targets: List<String>, val fileUrl: String = "", val r2Key: String = "", val previewUrl: String = "", val uiThumbUrl: String = "", val fileSize: Long = 0L, val fileFormat: String = "", val artboardSize: String = "", val keywordCount: Int = 0, val pinned: Boolean = false)

object StudioFirebaseConfig {
    const val API_KEY = "AIzaSyDU-JqiwCVTla3FToSzR2wLCEc1HVumUk4"
    const val AUTH_DOMAIN = "stock-automation-99ed7.firebaseapp.com"
    const val DATABASE_URL = "https://stock-automation-99ed7-default-rtdb.firebaseio.com"
    const val FIREBASE_PROJECT_ID = "stock-automation-99ed7"
    const val STORAGE_BUCKET = "stock-automation-99ed7.firebasestorage.app"
    const val MESSAGING_SENDER_ID = "31006332149"
    const val APP_ID = "1:31006332149:web:aa68dc8a4759f913a261bc"
    const val R2_WORKER_URL = "https://stock.graphics21-bd.workers.dev"
}

class StockRepository(private val context: Context) {
    private val prefs = context.getSharedPreferences("stock_content_studio_v38", Context.MODE_PRIVATE)
    private val http = OkHttpClient()

    var firebaseUrl: String
        get() = prefs.getString("fb_url", "https://stock-automation-99ed7-default-rtdb.firebaseio.com") ?: ""
        set(v) = prefs.edit().putString("fb_url", v).apply()

    var firebaseSecret: String
        get() = prefs.getString("fb_sec", "") ?: ""
        set(v) = prefs.edit().putString("fb_sec", v).apply()

    var r2Url: String
        get() = prefs.getString("r2_url", "https://stock.graphics21-bd.workers.dev") ?: ""
        set(v) = prefs.edit().putString("r2_url", v).apply()

    var r2Token: String
        get() = prefs.getString("r2_tok", "") ?: ""
        set(v) = prefs.edit().putString("r2_tok", v).apply()

    var ghRepo: String
        get() = prefs.getString("gh_repo", "") ?: ""
        set(v) = prefs.edit().putString("gh_repo", v).apply()

    var ghToken: String
        get() = prefs.getString("gh_tok", "") ?: ""
        set(v) = prefs.edit().putString("gh_tok", v).apply()

    var darkMode: Boolean
        get() = prefs.getBoolean("dark_v38", false)
        set(v) = prefs.edit().putBoolean("dark_v38", v).apply()

    private fun fbEndpoint(path: String): String {
        val base = "${firebaseUrl.trimEnd('/')}/$path.json"
        return if (firebaseSecret.isNotBlank()) "$base?auth=${URLEncoder.encode(firebaseSecret, "UTF-8")}" else base
    }

    suspend fun fetchQueue(): List<QueueRow> = withContext(Dispatchers.IO) {
        val req = Request.Builder().url(fbEndpoint("stockQueue")).get().build()
        http.newCall(req).execute().use { res ->
            val body = res.body?.string().orEmpty()
            if (!res.isSuccessful || body == "null" || body.isBlank()) return@withContext emptyList()
            val obj = JSONObject(body)
            val list = mutableListOf<QueueRow>()
            val keys = obj.keys()
            while (keys.hasNext()) {
                val k = keys.next()
                val it = obj.optJSONObject(k) ?: continue
                val tArr = it.optJSONArray("targets")
                val targets = buildList { if (tArr != null) for (i in 0 until tArr.length()) add(tArr.optString(i)) }
                list.add(QueueRow(k, it.optString("title", it.optString("fileName", k)), it.optString("fileName", ""), it.optString("contentType", ""), it.optString("status", "pending"), targets, it.optString("fileUrl", ""), it.optString("r2Key", ""), it.optString("previewUrl", ""), it.optString("uiThumbUrl", ""), it.optLong("fileSize", 0L), it.optString("fileFormat", ""), it.optString("artboardSize", ""), (it.optJSONArray("keywords")?.length() ?: it.optString("keywords", "").split(",").count { s -> s.isNotBlank() }), it.optBoolean("pinned", false)))
            }
            list.reversed().sortedByDescending { it.pinned }
        }
    }

    suspend fun fetchScheduleSettings(): Pair<Boolean, String> = withContext(Dispatchers.IO) {
        val req = Request.Builder().url(fbEndpoint("dashboardSettings")).get().build()
        http.newCall(req).execute().use { res ->
            val body = res.body?.string().orEmpty()
            if (res.isSuccessful && body.startsWith("{")) {
                val obj = JSONObject(body)
                val en = obj.optBoolean("scheduleEnabled", true)
                val tm = obj.optString("scheduleTime", "10:00").ifBlank { "10:00" }
                en to tm
            } else true to "10:00"
        }
    }

    suspend fun fetchGeminiKeysRaw(): String = withContext(Dispatchers.IO) {
        val req = Request.Builder().url(fbEndpoint("dashboardSettings/ai")).get().build()
        http.newCall(req).execute().use { res ->
            val body = res.body?.string().orEmpty()
            if (res.isSuccessful && body.startsWith("{")) JSONObject(body).optString("geminiKeys", "") else ""
        }
    }

    suspend fun saveGeminiKeysRaw(raw: String) = withContext(Dispatchers.IO) {
        val cleaned = raw.split(Regex("[,\\r\\n\\s]+")).map { it.trim() }.filter { it.isNotEmpty() }.distinct().joinToString("\n")
        val body = JSONObject().put("geminiKeys", cleaned).put("updatedAt", System.currentTimeMillis()).toString()
        val req = Request.Builder()
            .url(fbEndpoint("dashboardSettings/ai"))
            .patch(body.toRequestBody("application/json".toMediaType()))
            .build()
        http.newCall(req).execute().close()
    }

    suspend fun saveScheduleEnabled(enabled: Boolean) = withContext(Dispatchers.IO) {
        val body = JSONObject().put("scheduleEnabled", enabled).toString()
        val req = Request.Builder()
            .url(fbEndpoint("dashboardSettings"))
            .patch(body.toRequestBody("application/json".toMediaType()))
            .build()
        http.newCall(req).execute().close()
    }

    suspend fun fetchEarnings(): JSONObject = withContext(Dispatchers.IO) {
        val req = Request.Builder().url(fbEndpoint("earnings")).get().build()
        http.newCall(req).execute().use { res ->
            val body = res.body?.string().orEmpty()
            if (res.isSuccessful && body.startsWith("{")) JSONObject(body) else JSONObject()
        }
    }

    suspend fun listGithubSecrets(): List<String> = withContext(Dispatchers.IO) {
        if (ghRepo.isBlank() || ghToken.isBlank()) error("Save GitHub repo & PAT token first")
        val req = Request.Builder()
            .url("https://api.github.com/repos/$ghRepo/actions/secrets?per_page=100")
            .header("Accept", "application/vnd.github+json")
            .header("Authorization", "Bearer $ghToken")
            .get().build()
        http.newCall(req).execute().use { res ->
            if (!res.isSuccessful) error("List secrets HTTP ${res.code}")
            val arr = JSONObject(res.body?.string().orEmpty()).optJSONArray("secrets") ?: return@withContext emptyList()
            buildList { for (i in 0 until arr.length()) add(arr.getJSONObject(i).optString("name")) }.filter { it.isNotBlank() }
        }
    }

    suspend fun saveImportedSession(site: String, rawJson: String): Int = withContext(Dispatchers.IO) {
        val arr = if (rawJson.trim().startsWith("[")) org.json.JSONArray(rawJson.trim()) else JSONObject(rawJson.trim()).getJSONArray("cookies")
        val cleaned = org.json.JSONArray()
        for (i in 0 until arr.length()) {
            val c = arr.optJSONObject(i) ?: continue
            val nm = c.optString("name", "").trim()
            val dm = c.optString("domain", "").trim()
            if (nm.isEmpty() || dm.isEmpty()) continue
            cleaned.put(JSONObject().apply {
                put("name", nm); put("value", c.optString("value", "")); put("domain", dm)
                put("path", c.optString("path", "/")); put("secure", c.optBoolean("secure", false))
                put("httpOnly", c.optBoolean("httpOnly", false)); put("sameSite", c.optString("sameSite", ""))
                if (c.has("expirationDate")) put("expirationDate", c.optDouble("expirationDate", 0.0))
                else if (c.has("expires")) put("expirationDate", c.optDouble("expires", 0.0))
            })
        }
        if (cleaned.length() == 0) error("No valid cookies found in JSON")
        val payload = JSONObject().put("importedCookies", cleaned).put("source", "android_cookie_editor").put("updatedAt", System.currentTimeMillis()).toString()
        val req = Request.Builder().url(fbEndpoint("sessionCache/$site")).put(payload.toRequestBody("application/json".toMediaType())).build()
        http.newCall(req).execute().use { res -> if (!res.isSuccessful) error("Firebase HTTP ${res.code}") }
        cleaned.length()
    }

    suspend fun deleteGithubSecret(name: String) = withContext(Dispatchers.IO) {
        if (ghRepo.isBlank() || ghToken.isBlank()) error("Save GitHub repo & PAT token first")
        val req = Request.Builder()
            .url("https://api.github.com/repos/$ghRepo/actions/secrets/${URLEncoder.encode(name, "UTF-8")}")
            .header("Accept", "application/vnd.github+json")
            .header("Authorization", "Bearer $ghToken")
            .delete().build()
        http.newCall(req).execute().use { res ->
            if (!res.isSuccessful && res.code != 204) error("Delete HTTP ${res.code}")
        }
    }

    suspend fun pushGithubSecrets(secrets: Map<String, String>): Int = withContext(Dispatchers.IO) {
        if (ghRepo.isBlank() || ghToken.isBlank()) error("Save GitHub repo & PAT token first")
        val pkReq = Request.Builder()
            .url("https://api.github.com/repos/$ghRepo/actions/secrets/public-key")
            .header("Accept", "application/vnd.github+json")
            .header("Authorization", "Bearer $ghToken")
            .get().build()
        val pkJson = http.newCall(pkReq).execute().use { res ->
            if (!res.isSuccessful) error("Public key HTTP ${res.code}")
            JSONObject(res.body?.string().orEmpty())
        }
        val keyId = pkJson.getString("key_id")
        val pubKeyBytes = Base64.decode(pkJson.getString("key"), Base64.DEFAULT)
        val sodium = LazySodiumAndroid(SodiumAndroid())

        var pushed = 0
        for ((name, rawVal) in secrets) {
            val value = rawVal.trim()
            if (value.isEmpty()) continue
            val msgBytes = value.toByteArray(Charsets.UTF_8)
            val cipher = ByteArray(msgBytes.size + com.goterl.lazysodium.interfaces.Box.SEALBYTES)
            val ok = sodium.cryptoBoxSeal(cipher, msgBytes, msgBytes.size.toLong(), pubKeyBytes)
            if (!ok) error("Encryption failed for $name")
            val encB64 = Base64.encodeToString(cipher, Base64.NO_WRAP)
            val body = JSONObject().apply {
                put("encrypted_value", encB64)
                put("key_id", keyId)
            }
            val putReq = Request.Builder()
                .url("https://api.github.com/repos/$ghRepo/actions/secrets/$name")
                .header("Accept", "application/vnd.github+json")
                .header("Authorization", "Bearer $ghToken")
                .put(body.toString().toRequestBody("application/json".toMediaType()))
                .build()
            http.newCall(putReq).execute().use { res ->
                if (res.isSuccessful) pushed++
            }
        }
        pushed
    }

    suspend fun triggerGithubWorkflow(workflowFile: String, inputs: Map<String, String> = emptyMap()) = withContext(Dispatchers.IO) {
        if (ghRepo.isBlank() || ghToken.isBlank()) error("Save GitHub repo & PAT token first")
        val body = JSONObject().apply {
            put("ref", "main")
            put("inputs", JSONObject(inputs))
        }
        val req = Request.Builder()
            .url("https://api.github.com/repos/$ghRepo/actions/workflows/$workflowFile/dispatches")
            .header("Accept", "application/vnd.github+json")
            .header("Authorization", "Bearer $ghToken")
            .post(body.toString().toRequestBody("application/json".toMediaType()))
            .build()
        http.newCall(req).execute().use { res -> if (!res.isSuccessful) error("GitHub HTTP ${res.code}") }
    }

    suspend fun saveVpn(mode: String, name: String, config: String, user: String, pass: String, proxyServer: String = "", proxyUser: String = "", proxyPass: String = "", keepProxy: Boolean = false) = withContext(Dispatchers.IO) {
        val patch = JSONObject().put("mode", mode).put("keepProxy", keepProxy).put("proxy", JSONObject().put("server", proxyServer).put("username", proxyUser).put("password", proxyPass))
        if (config.isNotBlank()) {
            val pid = "prof_${System.currentTimeMillis()}"
            patch.put("activeProfileId", pid)
            val prof = JSONObject().put("name", name.ifBlank { pid }).put("type", if (mode == "wireguard") "wireguard" else "openvpn").put("config", config).put("username", user).put("password", pass)
            http.newCall(Request.Builder().url(fbEndpoint("dashboardSettings/vpn/profiles/$pid")).put(prof.toString().toRequestBody("application/json".toMediaType())).build()).execute().close()
        }
        http.newCall(Request.Builder().url(fbEndpoint("dashboardSettings/vpn")).patch(patch.toString().toRequestBody("application/json".toMediaType())).build()).execute().close()
    }

    private fun deleteFromR2(fileUrl: String, r2Key: String) {
        if (fileUrl.isBlank() && r2Key.isBlank()) return
        val baseR2 = r2Url.trimEnd('/')
        if (baseR2.isBlank()) return
        val payload = JSONObject().put("url", fileUrl).put("key", r2Key).toString()
        val rb = Request.Builder()
            .url("$baseR2/")
            .header("X-R2-Delete-Protocol", "r2-delete-v1")
            .delete(payload.toRequestBody("application/json".toMediaType()))
        if (r2Key.isNotBlank()) rb.header("X-File-Name", r2Key)
        if (r2Token.isNotBlank()) rb.header("X-Auth-Token", r2Token)
        runCatching { http.newCall(rb.build()).execute().close() }
    }

    suspend fun generateAiMetadata(uri: Uri, fileName: String, contentType: String): Triple<String, String, String> = withContext(Dispatchers.IO) {
        val aiRes = http.newCall(Request.Builder().url(fbEndpoint("dashboardSettings/ai")).get().build()).execute().use { it.body?.string().orEmpty() }
        val rawKeys = if (aiRes.startsWith("{")) JSONObject(aiRes).optString("geminiKeys", "") else ""
        val keys = rawKeys.split(Regex("[,\\r\\n]+")).map { it.trim() }.filter { it.isNotEmpty() }
        if (keys.isEmpty()) error("Save Gemini API key(s) in Web Panel first")
        val ext = fileName.substringAfterLast('.', "").lowercase()
        val parts = JSONArray().put(JSONObject().put("text", "You are a microstock SEO expert for Adobe Stock, Shutterstock, Freepik & Pond5. Return ONLY raw JSON with keys: title (50-140 chars, English, no brands), description (1-2 sentences), keywords (array of 45-49 ranked SEO keywords) for $contentType asset \"$fileName\"."))
        if (ext in listOf("jpg", "jpeg", "png", "webp")) {
            val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
            if (bytes != null && bytes.size < 4 * 1024 * 1024) {
                parts.put(JSONObject().put("inline_data", JSONObject().put("mime_type", if (ext == "png") "image/png" else "image/jpeg").put("data", Base64.encodeToString(bytes, Base64.NO_WRAP))))
            }
        }
        val reqBody = JSONObject()
            .put("contents", JSONArray().put(JSONObject().put("parts", parts)))
            .put("generationConfig", JSONObject().put("temperature", 0.35).put("responseMimeType", "application/json"))
            .toString()
        for (k in keys) {
            val req = Request.Builder()
                .url("https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-lite-latest:generateContent?key=${URLEncoder.encode(k, "UTF-8")}")
                .post(reqBody.toRequestBody("application/json".toMediaType()))
                .build()
            http.newCall(req).execute().use { res ->
                if (res.code == 429) return@use
                if (!res.isSuccessful) return@use
                val body = JSONObject(res.body?.string().orEmpty())
                val raw = body.optJSONArray("candidates")?.optJSONObject(0)?.optJSONObject("content")?.optJSONArray("parts")?.optJSONObject(0)?.optString("text", "") ?: ""
                val cleaned = raw.replace(Regex("^```json\\s*|```$", RegexOption.IGNORE_CASE), "").trim()
                val parsed = JSONObject(cleaned)
                val kwArr = parsed.optJSONArray("keywords")
                val kws = buildList { if (kwArr != null) for (i in 0 until minOf(kwArr.length(), 49)) add(kwArr.optString(i)) }.joinToString(", ")
                return@withContext Triple(parsed.optString("title", ""), parsed.optString("description", ""), kws)
            }
        }
        error("All Gemini API keys failed or rate-limited")
    }

    suspend fun generateAiMetadataForQueueRow(row: QueueRow): Boolean = withContext(Dispatchers.IO) {
        val aiRes = http.newCall(Request.Builder().url(fbEndpoint("dashboardSettings/ai")).get().build()).execute().use { it.body?.string().orEmpty() }
        val rawKeys = if (aiRes.startsWith("{")) JSONObject(aiRes).optString("geminiKeys", "") else ""
        val keys = rawKeys.split(Regex("[,\r\n]+")).map { it.trim() }.filter { it.isNotEmpty() }
        if (keys.isEmpty()) error("Save Gemini API key(s) in Web Panel first")
        val parts = JSONArray().put(JSONObject().put("text", "You are a microstock SEO expert for Adobe Stock, Shutterstock, Freepik & Pond5. Return ONLY raw JSON with keys: title (50-140 chars, English, no brands), description (1-2 sentences), keywords (array of 45-49 ranked SEO keywords) for ${row.contentType} asset \"${row.fileName}\"."))
        val imgUrl = row.previewUrl.ifBlank {
            row.uiThumbUrl.ifBlank {
                val l = row.fileUrl.lowercase()
                if (l.endsWith(".jpg") || l.endsWith(".jpeg") || l.endsWith(".png") || l.endsWith(".webp")) row.fileUrl else ""
            }
        }
        if (imgUrl.isNotBlank()) {
            runCatching {
                http.newCall(Request.Builder().url(imgUrl).get().build()).execute().use { r ->
                    val b = r.body?.bytes()
                    if (r.isSuccessful && b != null && b.size < 4 * 1024 * 1024) {
                        parts.put(JSONObject().put("inline_data", JSONObject().put("mime_type", if (imgUrl.lowercase().endsWith(".png")) "image/png" else "image/jpeg").put("data", Base64.encodeToString(b, Base64.NO_WRAP))))
                    }
                }
            }
        }
        val reqBody = JSONObject()
            .put("contents", JSONArray().put(JSONObject().put("parts", parts)))
            .put("generationConfig", JSONObject().put("temperature", 0.35).put("responseMimeType", "application/json"))
            .toString()
        for (k in keys) {
            val req = Request.Builder()
                .url("https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-lite-latest:generateContent?key=${URLEncoder.encode(k, "UTF-8")}")
                .post(reqBody.toRequestBody("application/json".toMediaType()))
                .build()
            val ok = http.newCall(req).execute().use { res ->
                if (!res.isSuccessful) return@use false
                val body = JSONObject(res.body?.string().orEmpty())
                val raw = body.optJSONArray("candidates")?.optJSONObject(0)?.optJSONObject("content")?.optJSONArray("parts")?.optJSONObject(0)?.optString("text", "") ?: ""
                val cleaned = raw.replace(Regex("^```json\\s*|```$", RegexOption.IGNORE_CASE), "").trim()
                val parsed = JSONObject(cleaned)
                val kwArr = parsed.optJSONArray("keywords")
                val kws = JSONArray()
                if (kwArr != null) for (i in 0 until minOf(kwArr.length(), 49)) {
                    val v = kwArr.optString(i).trim()
                    if (v.isNotEmpty()) kws.put(v)
                }
                val patch = JSONObject()
                    .put("title", parsed.optString("title", row.title))
                    .put("description", parsed.optString("description", ""))
                    .put("keywords", kws)
                http.newCall(Request.Builder().url(fbEndpoint("stockQueue/${row.id}")).patch(patch.toString().toRequestBody("application/json".toMediaType())).build()).execute().use { it.isSuccessful }
            }
            if (ok) return@withContext true
        }
        false
    }

    suspend fun togglePin(row: QueueRow) = withContext(Dispatchers.IO) {
        val next = !row.pinned
        val body = JSONObject().put("pinned", next).put("pinnedAt", if (next) System.currentTimeMillis() else JSONObject.NULL)
        http.newCall(Request.Builder().url(fbEndpoint("stockQueue/${row.id}")).patch(body.toString().toRequestBody("application/json".toMediaType())).build()).execute().close()
    }

    suspend fun deleteItem(row: QueueRow) = withContext(Dispatchers.IO) {
        deleteFromR2(row.fileUrl, row.r2Key)
        if (row.previewUrl.isNotBlank()) deleteFromR2(row.previewUrl, "")
        if (row.uiThumbUrl.isNotBlank()) deleteFromR2(row.uiThumbUrl, "")
        http.newCall(Request.Builder().url(fbEndpoint("stockQueue/${row.id}")).delete().build()).execute().close()
    }

    private fun extractArtboardSize(bytes: ByteArray, ext: String): String {
        return runCatching {
            val e = ext.lowercase()
            when {
                e == "eps" -> {
                    val scanLen = minOf(bytes.size, 524288)
                    val txt = String(bytes, 0, scanLen, Charsets.ISO_8859_1)
                    val m = Regex("%%(?:HiRes)?BoundingBox:\\s*([-\\d.]+)\\s+([-\\d.]+)\\s+([-\\d.]+)\\s+([-\\d.]+)").find(txt)
                    if (m != null) {
                        val w = Math.round(m.groupValues[3].toDouble() - m.groupValues[1].toDouble())
                        val h = Math.round(m.groupValues[4].toDouble() - m.groupValues[2].toDouble())
                        if (w > 0 && h > 0) "$w × $h pt" else ""
                    } else ""
                }
                e == "svg" -> {
                    val scanLen = minOf(bytes.size, 65536)
                    val txt = String(bytes, 0, scanLen, Charsets.ISO_8859_1)
                    val vb = Regex("viewBox\\s*=\\s*[\"']\\s*[-\\d.]+\\s+[-\\d.]+\\s+([\\d.]+)\\s+([\\d.]+)", RegexOption.IGNORE_CASE).find(txt)
                    if (vb != null) "${Math.round(vb.groupValues[1].toDouble())} × ${Math.round(vb.groupValues[2].toDouble())} px" else ""
                }
                e in listOf("jpg", "jpeg", "png", "webp", "gif") -> {
                    val opts = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts)
                    if (opts.outWidth > 0 && opts.outHeight > 0) "${opts.outWidth} × ${opts.outHeight} px" else ""
                }
                else -> ""
            }
        }.getOrDefault("")
    }

    private fun extractEpsPreviewJpeg(bytes: ByteArray): ByteArray? {
        return runCatching {
            val scanLen = minOf(bytes.size, 4 * 1024 * 1024)
            val text = String(bytes, 0, scanLen, Charsets.ISO_8859_1)
            val xmp = Regex("<xmpGImg:image>([\\s\\S]*?)</xmpGImg:image>", RegexOption.IGNORE_CASE).find(text)
            if (xmp != null) {
                val b64 = xmp.groupValues[1].replace(Regex("&#xA;|&#10;|\\s+", RegexOption.IGNORE_CASE), "")
                val dec = android.util.Base64.decode(b64, android.util.Base64.DEFAULT)
                if (dec.size > 256) return dec
            }
            for (i in 0 until scanLen - 4) {
                if (bytes[i] == 0xFF.toByte() && bytes[i + 1] == 0xD8.toByte() && bytes[i + 2] == 0xFF.toByte() &&
                    (bytes[i + 3] == 0xE0.toByte() || bytes[i + 3] == 0xE1.toByte() || bytes[i + 3] == 0xDB.toByte())
                ) {
                    for (j in i + 4 until bytes.size - 1) {
                        if (bytes[j] == 0xFF.toByte() && bytes[j + 1] == 0xD9.toByte()) {
                            if (j + 2 - i > 256) return bytes.copyOfRange(i, j + 2)
                            break
                        }
                    }
                }
            }
            null
        }.getOrNull()
    }

    fun getFileName(uri: Uri): String {
        context.contentResolver.query(uri, null, null, null, null)?.use { c ->
            val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
            if (idx >= 0 && c.moveToFirst()) return c.getString(idx)
        }
        return "asset_${System.currentTimeMillis()}"
    }

    suspend fun uploadAndEnqueue(
        uri: Uri,
        contentType: String,
        targets: List<String>,
        title: String,
        keywords: List<String>,
        isAi: Boolean,
        isEditorial: Boolean,
    ) = withContext(Dispatchers.IO) {
        val fileName = getFileName(uri)
        val clean = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
        val r2Key = "stock/${System.currentTimeMillis()}_$clean"
        val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: error("Unable to read file")

        val upReqBuilder = Request.Builder()
            .url("${r2Url.trimEnd('/')}/")
            .header("X-File-Name", r2Key)
            .header("X-File-Type", context.contentResolver.getType(uri) ?: "application/octet-stream")
            .post(bytes.toRequestBody("application/octet-stream".toMediaType()))
        if (r2Token.isNotBlank()) upReqBuilder.header("X-Auth-Token", r2Token)

        val upJson = http.newCall(upReqBuilder.build()).execute().use { res ->
            if (!res.isSuccessful) error("R2 upload failed (${res.code})")
            JSONObject(res.body?.string().orEmpty())
        }

        var uiThumbUrl = ""
        var uiThumbFileName = ""
        if (clean.lowercase().endsWith(".eps")) {
            val jpgBytes = extractEpsPreviewJpeg(bytes)
            if (jpgBytes != null) {
                runCatching {
                    val pName = "${clean.substringBeforeLast('.')}_preview.jpg"
                    val pKey = "stock/previews/${System.currentTimeMillis()}_$pName"
                    val pReq = Request.Builder()
                        .url("${r2Url.trimEnd('/')}/")
                        .header("X-File-Name", pKey)
                        .header("X-File-Type", "image/jpeg")
                        .post(jpgBytes.toRequestBody("image/jpeg".toMediaType()))
                    if (r2Token.isNotBlank()) pReq.header("X-Auth-Token", r2Token)
                    http.newCall(pReq.build()).execute().use { pRes ->
                        if (pRes.isSuccessful) {
                            val pJson = JSONObject(pRes.body?.string().orEmpty())
                            uiThumbUrl = pJson.optString("url", "")
                            uiThumbFileName = pName
                        }
                    }
                }
            }
        }

        val payload = JSONObject().apply {
            put("fileName", fileName)
            put("fileUrl", upJson.optString("url", ""))
            put("r2Key", upJson.optString("key", r2Key))
            put("uiThumbUrl", uiThumbUrl)
            put("uiThumbFileName", uiThumbFileName)
            put("fileSize", bytes.size.toLong())
            put("fileFormat", clean.substringAfterLast('.', "").uppercase())
            put("artboardSize", extractArtboardSize(bytes, clean.substringAfterLast('.', "")))
            put("contentType", contentType)
            put("isAI", isAi)
            put("isEditorial", isEditorial)
            put("autoConvertVector", true)
            put("targets", JSONArray(targets))
            put("title", title.ifBlank { fileName.substringBeforeLast('.') })
            put("description", title.ifBlank { fileName })
            put("keywords", JSONArray(keywords))
            put("status", "pending")
            put("scheduledDate", "")
            put("createdAt", System.currentTimeMillis())
        }
        val fbReq = Request.Builder()
            .url(fbEndpoint("stockQueue"))
            .post(payload.toString().toRequestBody("application/json".toMediaType()))
            .build()
        http.newCall(fbReq).execute().use { res ->
            if (!res.isSuccessful) error("Firebase save failed (${res.code})")
        }
    }
}
