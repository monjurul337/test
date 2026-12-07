package com.stockcontentstudio.app

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.net.URLEncoder
import java.util.concurrent.TimeUnit

object ApiClient {
    private val http = OkHttpClient.Builder()
        .connectTimeout(25, TimeUnit.SECONDS)
        .readTimeout(60, TimeUnit.SECONDS)
        .writeTimeout(120, TimeUnit.SECONDS)
        .build()

    private val JSON_MT = "application/json; charset=utf-8".toMediaType()

    private fun fbUrl(settings: AppSettings, path: String): String {
        val base = settings.firebaseUrl.trim().trimEnd('/')
        val clean = path.trimStart('/')
        val auth = if (settings.firebaseSecret.isNotBlank()) "?auth=${URLEncoder.encode(settings.firebaseSecret, "UTF-8")}" else ""
        return "$base/$clean.json$auth"
    }

    suspend fun fbGet(settings: AppSettings, path: String): String? = withContext(Dispatchers.IO) {
        val req = Request.Builder().url(fbUrl(settings, path)).get().build()
        http.newCall(req).execute().use { res ->
            if (!res.isSuccessful) return@withContext null
            val body = res.body?.string()
            if (body.isNullOrBlank() || body == "null") null else body
        }
    }

    suspend fun fbPut(settings: AppSettings, path: String, jsonBody: String): Boolean = withContext(Dispatchers.IO) {
        val req = Request.Builder()
            .url(fbUrl(settings, path))
            .put(jsonBody.toRequestBody(JSON_MT))
            .build()
        http.newCall(req).execute().use { it.isSuccessful }
    }

    suspend fun fbPatch(settings: AppSettings, path: String, jsonBody: String): Boolean = withContext(Dispatchers.IO) {
        val req = Request.Builder()
            .url(fbUrl(settings, path))
            .patch(jsonBody.toRequestBody(JSON_MT))
            .build()
        http.newCall(req).execute().use { it.isSuccessful }
    }

    suspend fun fbPost(settings: AppSettings, path: String, jsonBody: String): String? = withContext(Dispatchers.IO) {
        val req = Request.Builder()
            .url(fbUrl(settings, path))
            .post(jsonBody.toRequestBody(JSON_MT))
            .build()
        http.newCall(req).execute().use { res ->
            if (!res.isSuccessful) return@withContext null
            val raw = res.body?.string() ?: return@withContext null
            runCatching { JSONObject(raw).optString("name", "") }.getOrNull()
        }
    }

    suspend fun fbDelete(settings: AppSettings, path: String): Boolean = withContext(Dispatchers.IO) {
        val req = Request.Builder().url(fbUrl(settings, path)).delete().build()
        http.newCall(req).execute().use { it.isSuccessful }
    }

    suspend fun uploadToR2(
        settings: AppSettings,
        fileName: String,
        bytes: ByteArray,
        mimeType: String
    ): Pair<String, String> = withContext(Dispatchers.IO) {
        val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
        val r2Key = "uploads/${System.currentTimeMillis()}_$safeName"
        val url = "${settings.r2WorkerUrl.trim().trimEnd('/')}/$r2Key"
        val rb = Request.Builder()
            .url(url)
            .put(bytes.toRequestBody(mimeType.toMediaType()))
        if (settings.r2AuthToken.isNotBlank()) {
            rb.header("X-Auth-Token", settings.r2AuthToken)
        }
        http.newCall(rb.build()).execute().use { res ->
            if (!res.isSuccessful) throw RuntimeException("R2 HTTP ${res.code}: ${res.body?.string()?.take(140)}")
        }
        r2Key to url
    }

    suspend fun deleteFromR2(settings: AppSettings, r2Key: String): Boolean = withContext(Dispatchers.IO) {
        if (r2Key.isBlank()) return@withContext true
        val url = "${settings.r2WorkerUrl.trim().trimEnd('/')}/${r2Key.trimStart('/')}"
        val rb = Request.Builder().url(url).delete()
        if (settings.r2AuthToken.isNotBlank()) rb.header("X-Auth-Token", settings.r2AuthToken)
        runCatching { http.newCall(rb.build()).execute().use { it.isSuccessful } }.getOrDefault(false)
    }

    suspend fun fetchAllQueues(settings: AppSettings): List<QueueItem> = withContext(Dispatchers.IO) {
        val items = mutableListOf<QueueItem>()
        for (node in AppCatalog.allQueueNodes) {
            val raw = fbGet(settings, node) ?: continue
            val obj = runCatching { JSONObject(raw) }.getOrNull() ?: continue
            val keys = obj.keys()
            while (keys.hasNext()) {
                val id = keys.next()
                val it = obj.optJSONObject(id) ?: continue
                val kwList = mutableListOf<String>()
                val rawKw = it.opt("keywords")
                when (rawKw) {
                    is JSONArray -> for (i in 0 until rawKw.length()) kwList.add(rawKw.optString(i))
                    is String -> rawKw.split(",").map { s -> s.trim() }.filter { s -> s.isNotEmpty() }.forEach { kwList.add(it) }
                }
                val tList = mutableListOf<String>()
                val rawT = it.optJSONArray("targets")
                if (rawT != null) for (i in 0 until rawT.length()) tList.add(rawT.optString(i))

                val srMap = mutableMapOf<String, String>()
                val srObj = it.optJSONObject("siteResults")
                if (srObj != null) {
                    val sk = srObj.keys()
                    while (sk.hasNext()) {
                        val sName = sk.next()
                        srMap[sName] = srObj.optJSONObject(sName)?.optString("status", "") ?: ""
                    }
                }

                items.add(
                    QueueItem(
                        id = id,
                        queueNode = node,
                        fileName = it.optString("fileName", "asset"),
                        fileUrl = it.optString("fileUrl", ""),
                        r2Key = it.optString("r2Key", ""),
                        thumbUrl = it.optString("uiThumbUrl", "").ifBlank { it.optString("previewUrl", "") },
                        title = it.optString("title", it.optString("fileName", "Untitled")),
                        description = it.optString("description", ""),
                        keywords = kwList,
                        contentType = it.optString("contentType", "PHOTO").uppercase(),
                        status = it.optString("status", "pending").lowercase(),
                        targets = tList,
                        isAI = it.optBoolean("isAI", false),
                        autoConvertVector = it.optBoolean("autoConvertVector", true),
                        pinned = it.optBoolean("pinned", false),
                        retryCount = it.optInt("retryCount", 0),
                        createdAt = it.optLong("createdAt", 0L),
                        siteStatuses = srMap,
                    )
                )
            }
        }
        items.sortedWith(compareByDescending<QueueItem> { it.pinned }.thenByDescending { it.createdAt })
    }

    suspend fun fetchEarnings(settings: AppSettings): Pair<List<SiteEarning>, List<SaleItem>> = withContext(Dispatchers.IO) {
        val raw = fbGet(settings, "earnings")
        val root = if (raw != null) runCatching { JSONObject(raw) }.getOrNull() else null
        val sites = AppCatalog.platforms.map { p ->
            val sub = root?.optJSONObject(p.id)
            val avail = when (p.id) {
                "adobe" -> sub?.optDouble("available", 0.0) ?: 0.0
                "shutterstock" -> sub?.optDouble("unpaid", 0.0) ?: 0.0
                else -> sub?.optDouble("balance", 0.0) ?: 0.0
            }
            SiteEarning(
                id = p.id,
                name = p.name,
                available = if (avail.isNaN()) 0.0 else avail,
                month = (sub?.optDouble("monthEarnings", 0.0) ?: 0.0).let { if (it.isNaN()) 0.0 else it },
                total = (sub?.optDouble("totalEarnings", 0.0) ?: 0.0).let { if (it.isNaN()) 0.0 else it },
                downloads = sub?.optInt("downloads", 0) ?: 0,
                threshold = p.threshold,
                synced = sub != null,
            )
        }

        val sales = mutableListOf<SaleItem>()
        val salesArr = root?.optJSONArray("recentSales")
        if (salesArr != null) {
            for (i in 0 until minOf(salesArr.length(), 25)) {
                val o = salesArr.optJSONObject(i) ?: continue
                sales.add(
                    SaleItem(
                        title = o.optString("title", "Stock Asset"),
                        platform = o.optString("platform", ""),
                        amount = o.optDouble("amount", 0.0).let { if (it.isNaN()) 0.0 else it },
                        date = o.optString("date", ""),
                        count = o.optInt("count", 1),
                    )
                )
            }
        }
        sites to sales
    }

    suspend fun fetchGhRuns(settings: AppSettings): List<GhRun> = withContext(Dispatchers.IO) {
        if (settings.ghRepo.isBlank() || settings.ghToken.isBlank()) return@withContext emptyList()
        val req = Request.Builder()
            .url("https://api.github.com/repos/${settings.ghRepo}/actions/runs?per_page=10")
            .header("Authorization", "Bearer ${settings.ghToken}")
            .header("Accept", "application/vnd.github+json")
            .build()
        http.newCall(req).execute().use { res ->
            if (!res.isSuccessful) return@withContext emptyList()
            val arr = JSONObject(res.body?.string() ?: "{}").optJSONArray("workflow_runs") ?: return@withContext emptyList()
            val out = mutableListOf<GhRun>()
            for (i in 0 until arr.length()) {
                val r = arr.optJSONObject(i) ?: continue
                out.add(
                    GhRun(
                        id = r.optLong("id", 0L),
                        name = r.optString("name", "Workflow"),
                        status = r.optString("status", ""),
                        conclusion = r.optString("conclusion", ""),
                        createdAt = r.optString("created_at", ""),
                        htmlUrl = r.optString("html_url", ""),
                    )
                )
            }
            out
        }
    }

    suspend fun triggerGhWorkflow(settings: AppSettings, workflowFile: String, inputs: Map<String, String>): String = withContext(Dispatchers.IO) {
        if (settings.ghRepo.isBlank() || settings.ghToken.isBlank()) return@withContext "Save GitHub Repo & PAT Token first"
        val payload = JSONObject().apply {
            put("ref", settings.ghBranch.ifBlank { "main" })
            put("inputs", JSONObject(inputs))
        }
        val req = Request.Builder()
            .url("https://api.github.com/repos/${settings.ghRepo}/actions/workflows/$workflowFile/dispatches")
            .header("Authorization", "Bearer ${settings.ghToken}")
            .header("Accept", "application/vnd.github+json")
            .post(payload.toString().toRequestBody(JSON_MT))
            .build()
        http.newCall(req).execute().use { res ->
            if (res.code == 204 || res.isSuccessful) "OK" else "HTTP ${res.code}: ${res.body?.string()?.take(120)}"
        }
    }

    suspend fun cancelGhRun(settings: AppSettings, runId: Long): Boolean = withContext(Dispatchers.IO) {
        if (settings.ghRepo.isBlank() || settings.ghToken.isBlank()) return@withContext false
        val req = Request.Builder()
            .url("https://api.github.com/repos/${settings.ghRepo}/actions/runs/$runId/cancel")
            .header("Authorization", "Bearer ${settings.ghToken}")
            .header("Accept", "application/vnd.github+json")
            .post("{}".toRequestBody(JSON_MT))
            .build()
        http.newCall(req).execute().use { it.isSuccessful }
    }

    suspend fun generateAiMetadata(settings: AppSettings, fileName: String, contentType: String): Triple<String, String, List<String>> = withContext(Dispatchers.IO) {
        if (settings.geminiApiKey.isBlank()) throw RuntimeException("Set Gemini API Key in Control tab first")
        val prompt = """
            Generate commercial microstock SEO metadata for a $contentType file named "$fileName".
            Return STRICT JSON only: {"title":"...","description":"...","keywords":["k1","k2",...]}
            Rules:
            - Title: 50-95 chars, natural commercial English, zero brand/trademark/file-extension words.
            - Keywords: 40-48 single/short English terms ordered by 3-tier priority (1-10 core subject, 11-30 concept/use-case, 31-48 style/mood).
            - Zero trademarks (no Adobe, Shutterstock, Freepik, EPS, 4K, HD, royalty free).
        """.trimIndent()
        val body = JSONObject().apply {
            put("contents", JSONArray().put(JSONObject().put("parts", JSONArray().put(JSONObject().put("text", prompt)))))
            put("generationConfig", JSONObject().put("responseMimeType", "application/json"))
        }
        val url = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${URLEncoder.encode(settings.geminiApiKey, "UTF-8")}"
        val req = Request.Builder().url(url).post(body.toString().toRequestBody(JSON_MT)).build()
        http.newCall(req).execute().use { res ->
            if (!res.isSuccessful) throw RuntimeException("Gemini HTTP ${res.code}")
            val root = JSONObject(res.body?.string() ?: "{}")
            val text = root.optJSONArray("candidates")?.optJSONObject(0)
                ?.optJSONObject("content")?.optJSONArray("parts")?.optJSONObject(0)
                ?.optString("text", "") ?: throw RuntimeException("Empty Gemini response")
            val clean = text.trim().removePrefix("```json").removePrefix("```").removeSuffix("```").trim()
            val j = JSONObject(clean)
            val title = j.optString("title", fileName.substringBeforeLast('.'))
            val desc = j.optString("description", title)
            val kwArr = j.optJSONArray("keywords") ?: JSONArray()
            val kws = mutableListOf<String>()
            for (i in 0 until kwArr.length()) kws.add(kwArr.optString(i))
            Triple(title, desc, AppCatalog.sanitizeKeywords(kws))
        }
    }
}
