package com.stockcontentstudio.app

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
import java.util.concurrent.TimeUnit

data class EarningsBundle(
    val sites: List<SiteEarning>,
    val sales: List<SaleItem>,
    val daily: List<DailyPoint>,
    val bestSellers: List<SaleItem>,
    val payments: List<PaymentItem> = emptyList(),
    val byContentType: Map<String, Pair<Double, Int>> = emptyMap(),
    val portfolioBySite: Map<String, Triple<Int, Int, Int>> = emptyMap(),
    val portfolioItems: List<PortfolioItem> = emptyList()
)

object ApiClient {
    private val http = OkHttpClient.Builder()
        .connectTimeout(25, TimeUnit.SECONDS)
        .readTimeout(60, TimeUnit.SECONDS)
        .writeTimeout(120, TimeUnit.SECONDS)
        .build()

    private val JSON_MT = "application/json; charset=utf-8".toMediaType()
    private val sodium by lazy { LazySodiumAndroid(SodiumAndroid()) }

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
        val req = Request.Builder().url(fbUrl(settings, path)).put(jsonBody.toRequestBody(JSON_MT)).build()
        http.newCall(req).execute().use { it.isSuccessful }
    }

    suspend fun fbPatch(settings: AppSettings, path: String, jsonBody: String): Boolean = withContext(Dispatchers.IO) {
        val req = Request.Builder().url(fbUrl(settings, path)).patch(jsonBody.toRequestBody(JSON_MT)).build()
        http.newCall(req).execute().use { it.isSuccessful }
    }

    suspend fun fbPost(settings: AppSettings, path: String, jsonBody: String): String? = withContext(Dispatchers.IO) {
        val req = Request.Builder().url(fbUrl(settings, path)).post(jsonBody.toRequestBody(JSON_MT)).build()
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
        val rb = Request.Builder().url(url).put(bytes.toRequestBody(mimeType.toMediaType()))
        if (settings.r2AuthToken.isNotBlank()) rb.header("X-Auth-Token", settings.r2AuthToken)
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
                when (val rawKw = it.opt("keywords")) {
                    is JSONArray -> for (i in 0 until rawKw.length()) kwList.add(rawKw.optString(i))
                    is String -> rawKw.split(",").map { s -> s.trim() }.filter { s -> s.isNotEmpty() }.forEach { kwList.add(it) }
                }
                val tList = mutableListOf<String>()
                val rawT = it.optJSONArray("targets")
                if (rawT != null) for (i in 0 until rawT.length()) tList.add(rawT.optString(i))

                val srMap = mutableMapOf<String, String>()
                val errMap = mutableMapOf<String, String>()
                val srObj = it.optJSONObject("siteResults")
                if (srObj != null) {
                    val sk = srObj.keys()
                    while (sk.hasNext()) {
                        val sName = sk.next()
                        val sub = srObj.optJSONObject(sName)
                        srMap[sName] = sub?.optString("status", "") ?: ""
                        val err = sub?.optString("error", "") ?: ""
                        if (err.isNotBlank()) errMap[sName] = err
                    }
                }

                items.add(
                    QueueItem(
                        id = id,
                        queueNode = node,
                        fileName = it.optString("fileName", "asset"),
                        fileUrl = it.optString("fileUrl", ""),
                        r2Key = it.optString("r2Key", ""),
                        previewUrl = it.optString("previewUrl", ""),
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
                        fileFormat = it.optString("fileFormat", ""),
                        fileSize = it.optString("fileSize", ""),
                        siteStatuses = srMap,
                        siteErrors = errMap,
                        scheduledDate = it.optString("scheduledDate", ""),
                        pinnedAt = it.optLong("pinnedAt", 0L),
                    )
                )
            }
        }
        items.sortedWith(compareByDescending<QueueItem> { it.pinned }.thenByDescending { it.createdAt })
    }

    suspend fun fetchEarningsBundle(settings: AppSettings): EarningsBundle = withContext(Dispatchers.IO) {
        val raw = fbGet(settings, "earnings")
        val root = if (raw != null) runCatching { JSONObject(raw) }.getOrNull() else null
        val sites = AppCatalog.platforms.map { p ->
            val sub = root?.optJSONObject(p.id)
            val avail = when (p.id) {
                "adobe" -> sub?.optDouble("available", 0.0) ?: 0.0
                "shutterstock" -> sub?.optDouble("unpaid", 0.0) ?: 0.0
                else -> sub?.optDouble("balance", 0.0) ?: 0.0
            }
            // Total: totalEarnings first; web fallback — adobe yearlyEarnings, shutterstock lifetimeTotal.
            val totalRaw = (sub?.optDouble("totalEarnings", 0.0) ?: 0.0).let { if (it.isNaN()) 0.0 else it }
            val total = when {
                totalRaw != 0.0 -> totalRaw
                p.id == "adobe" -> (sub?.optDouble("yearlyEarnings", 0.0) ?: 0.0).let { if (it != 0.0 && !it.isNaN()) it else avail }
                p.id == "shutterstock" -> (sub?.optDouble("lifetimeTotal", 0.0) ?: 0.0).let { if (it != 0.0 && !it.isNaN()) it else avail }
                else -> totalRaw
            }
            SiteEarning(
                id = p.id,
                name = p.name,
                available = if (avail.isNaN()) 0.0 else avail,
                month = (sub?.optDouble("monthEarnings", 0.0) ?: 0.0).let { if (it.isNaN()) 0.0 else it },
                total = total,
                downloads = sub?.optInt("downloads", 0) ?: 0,
                threshold = p.threshold,
                synced = sub != null,
            )
        }

        val sales = mutableListOf<SaleItem>()
        val salesArr = root?.optJSONArray("recentSales")
        if (salesArr != null) {
            for (i in 0 until minOf(salesArr.length(), 40)) {
                val o = salesArr.optJSONObject(i) ?: continue
                sales.add(
                    SaleItem(
                        title = o.optString("title", "Stock Asset"),
                        platform = o.optString("platform", ""),
                        amount = o.optDouble("amount", 0.0).let { if (it.isNaN()) 0.0 else it },
                        date = o.optString("date", ""),
                        count = o.optInt("count", 1),
                        mediaType = o.optString("mediaType", "ASSET").ifBlank { "ASSET" },
                        thumbUrl = o.optString("thumbUrl", ""),
                        itemId = o.optString("itemId", ""),
                        country = o.optString("country", ""),
                        downloads = o.optInt("downloads", 1),
                    )
                )
            }
        }

        val daily = mutableListOf<DailyPoint>()
        val dailyArr = root?.optJSONArray("daily")
        if (dailyArr != null) {
            for (i in 0 until dailyArr.length()) {
                val o = dailyArr.optJSONObject(i) ?: continue
                daily.add(
                    DailyPoint(
                        date = o.optString("date", ""),
                        label = o.optString("label", o.optString("date", "")),
                        adobe = o.optDouble("adobe", 0.0).let { if (it.isNaN()) 0.0 else it },
                        shutterstock = o.optDouble("shutterstock", 0.0).let { if (it.isNaN()) 0.0 else it },
                        pond5 = o.optDouble("pond5", 0.0).let { if (it.isNaN()) 0.0 else it },
                        freepik = o.optDouble("freepik", 0.0).let { if (it.isNaN()) 0.0 else it },
                        vecteezy = o.optDouble("vecteezy", 0.0).let { if (it.isNaN()) 0.0 else it },
                        istock = o.optDouble("istock", 0.0).let { if (it.isNaN()) 0.0 else it },
                    )
                )
            }
        }

        val bestMap = linkedMapOf<String, SaleItem>()
        sales.forEach { s ->
            val key = s.title.trim().lowercase()
            val cur = bestMap[key]
            if (cur == null) {
                bestMap[key] = s
            } else {
                bestMap[key] = cur.copy(amount = cur.amount + s.amount, count = cur.count + s.count)
            }
        }
        val bestSellers = bestMap.values.sortedByDescending { it.amount }.take(8)

        val payments = mutableListOf<PaymentItem>()
        val payArr = root?.optJSONArray("payments")
        if (payArr != null) {
            for (i in 0 until payArr.length()) {
                val o = payArr.optJSONObject(i) ?: continue
                payments.add(
                    PaymentItem(
                        platform = o.optString("platform", ""),
                        date = o.optString("date", ""),
                        amount = o.optDouble("amount", 0.0).let { if (it.isNaN()) 0.0 else it },
                        status = o.optString("status", "")
                    )
                )
            }
        }

        // byContentType: root object first, else merge per-site objects.
        val ctTypes = listOf("VIDEO", "PHOTO", "VECTOR", "PSD", "MOTION", "AUDIO")
        val ctMap = mutableMapOf<String, Pair<Double, Int>>()
        fun readCtObj(obj: JSONObject?) {
            if (obj == null) return
            for (t in ctTypes) {
                val rec = obj.optJSONObject(t) ?: continue
                val amt = rec.optDouble("amount", 0.0).let { if (it.isNaN()) 0.0 else it }
                val dl = rec.optInt("downloads", 0)
                val cur = ctMap[t]
                ctMap[t] = if (cur == null) amt to dl else (cur.first + amt) to (cur.second + dl)
            }
        }
        readCtObj(root?.optJSONObject("byContentType"))
        if (ctMap.isEmpty()) {
            for (p in AppCatalog.platforms) readCtObj(root?.optJSONObject(p.id)?.optJSONObject("byContentType"))
        }

        val portfolioBySite = mutableMapOf<String, Triple<Int, Int, Int>>()
        val portfolioItems = mutableListOf<PortfolioItem>()
        val psObj = root?.optJSONObject("portfolioStatus")
        if (psObj != null) {
            val bySite = psObj.optJSONObject("bySite")
            if (bySite != null) {
                val ks = bySite.keys()
                while (ks.hasNext()) {
                    val k = ks.next()
                    val sv = bySite.optJSONObject(k) ?: continue
                    portfolioBySite[k.lowercase()] = Triple(
                        sv.optInt("approved", 0), sv.optInt("pending", 0), sv.optInt("rejected", 0)
                    )
                }
            }
            val psArr = psObj.optJSONArray("items")
            if (psArr != null) {
                for (i in 0 until psArr.length()) {
                    val o = psArr.optJSONObject(i) ?: continue
                    portfolioItems.add(
                        PortfolioItem(
                            platform = o.optString("platform", ""),
                            status = o.optString("status", "pending"),
                            title = o.optString("title", ""),
                            id = o.optString("id", ""),
                            mediaType = o.optString("mediaType", "ASSET").ifBlank { "ASSET" },
                            thumbUrl = o.optString("thumbUrl", ""),
                            reason = o.optString("reason", "")
                        )
                    )
                }
            }
        }

        EarningsBundle(sites, sales, daily, bestSellers, payments, ctMap, portfolioBySite, portfolioItems)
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

    suspend fun listGhSecrets(settings: AppSettings): List<String> = withContext(Dispatchers.IO) {
        if (settings.ghRepo.isBlank() || settings.ghToken.isBlank()) return@withContext emptyList()
        val req = Request.Builder()
            .url("https://api.github.com/repos/${settings.ghRepo}/actions/secrets?per_page=100")
            .header("Authorization", "Bearer ${settings.ghToken}")
            .header("Accept", "application/vnd.github+json")
            .build()
        http.newCall(req).execute().use { res ->
            if (!res.isSuccessful) return@withContext emptyList()
            val arr = JSONObject(res.body?.string() ?: "{}").optJSONArray("secrets") ?: return@withContext emptyList()
            val out = mutableListOf<String>()
            for (i in 0 until arr.length()) {
                val nm = arr.optJSONObject(i)?.optString("name", "") ?: ""
                if (nm.isNotBlank()) out.add(nm)
            }
            out
        }
    }

    suspend fun pushGhSecrets(settings: AppSettings, secretsMap: Map<String, String>): Int = withContext(Dispatchers.IO) {
        if (settings.ghRepo.isBlank() || settings.ghToken.isBlank()) throw RuntimeException("Save GitHub Repo & PAT Token first")
        val nonEmpty = secretsMap.filterValues { it.isNotBlank() }
        if (nonEmpty.isEmpty()) throw RuntimeException("Fill at least one secret value first")

        val pkReq = Request.Builder()
            .url("https://api.github.com/repos/${settings.ghRepo}/actions/secrets/public-key")
            .header("Authorization", "Bearer ${settings.ghToken}")
            .header("Accept", "application/vnd.github+json")
            .build()
        val (keyId, pubKeyB64) = http.newCall(pkReq).execute().use { res ->
            if (!res.isSuccessful) throw RuntimeException("Public key HTTP ${res.code}")
            val j = JSONObject(res.body?.string() ?: "{}")
            j.getString("key_id") to j.getString("key")
        }
        val pubKeyBytes = Base64.decode(pubKeyB64, Base64.DEFAULT)

        var pushed = 0
        for ((name, value) in nonEmpty) {
            val msgBytes = value.toByteArray(Charsets.UTF_8)
            val cipher = ByteArray(msgBytes.size + 48)
            val ok = sodium.cryptoBoxSeal(cipher, msgBytes, msgBytes.size.toLong(), pubKeyBytes)
            if (!ok) throw RuntimeException("SealedBox encryption failed for $name")
            val encB64 = Base64.encodeToString(cipher, Base64.NO_WRAP)

            val body = JSONObject().apply {
                put("encrypted_value", encB64)
                put("key_id", keyId)
            }.toString()
            val putReq = Request.Builder()
                .url("https://api.github.com/repos/${settings.ghRepo}/actions/secrets/$name")
                .header("Authorization", "Bearer ${settings.ghToken}")
                .header("Accept", "application/vnd.github+json")
                .put(body.toRequestBody(JSON_MT))
                .build()
            http.newCall(putReq).execute().use { res ->
                if (!res.isSuccessful) throw RuntimeException("Secret $name HTTP ${res.code}")
            }
            pushed++
        }
        pushed
    }

    suspend fun deleteGhSecret(settings: AppSettings, secretName: String): Boolean = withContext(Dispatchers.IO) {
        if (settings.ghRepo.isBlank() || settings.ghToken.isBlank()) return@withContext false
        val req = Request.Builder()
            .url("https://api.github.com/repos/${settings.ghRepo}/actions/secrets/${URLEncoder.encode(secretName, "UTF-8")}")
            .header("Authorization", "Bearer ${settings.ghToken}")
            .header("Accept", "application/vnd.github+json")
            .delete()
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

    // ===== VPN (dashboardSettings/vpn) =====

    private fun parseIpInfo(raw: Any?): IpInfo? {
        return when (raw) {
            is JSONObject -> IpInfo(
                ip = raw.optString("ip", ""),
                city = raw.optString("city", ""),
                country = raw.optString("country", "")
            )
            is String -> if (raw.isBlank()) null else IpInfo(ip = raw)
            else -> null
        }
    }

    private fun parseVpnTest(o: JSONObject?): VpnTestResult? {
        if (o == null) return null
        val ipAfter = parseIpInfo(o.opt("ipAfter"))
            ?: if (o.has("ip")) IpInfo(
                ip = o.optString("ip", ""),
                city = o.optString("city", ""),
                country = o.optString("country", "")
            ) else null
        return VpnTestResult(
            status = o.optString("status", ""),
            stage = o.optString("stage", ""),
            at = o.optLong("at", 0L),
            profileName = o.optString("profileName", ""),
            profileId = o.optString("profileId", ""),
            ipBefore = parseIpInfo(o.opt("ipBefore")),
            ipAfter = ipAfter,
            message = o.optString("message", "").ifBlank { o.optString("error", "") },
            durationMs = o.optLong("durationMs", 0L),
            runUrl = o.optString("runUrl", ""),
            logTail = o.optString("logTail", "")
        )
    }

    suspend fun fetchVpn(settings: AppSettings): VpnState = withContext(Dispatchers.IO) {
        val raw = fbGet(settings, "dashboardSettings/vpn") ?: return@withContext VpnState()
        val obj = runCatching { JSONObject(raw) }.getOrNull() ?: return@withContext VpnState()
        val mode = obj.optString("mode", "direct").ifBlank { "direct" }

        val profiles = mutableListOf<VpnProfile>()
        val profObj = obj.optJSONObject("profiles")
        if (profObj != null) {
            val ks = profObj.keys()
            while (ks.hasNext()) {
                val id = ks.next()
                val p = profObj.optJSONObject(id) ?: continue
                profiles.add(
                    VpnProfile(
                        id = id,
                        name = p.optString("name", id),
                        type = p.optString("type", "openvpn").ifBlank { "openvpn" },
                        config = p.optString("config", ""),
                        username = p.optString("username", ""),
                        password = p.optString("password", ""),
                        extra = p.optString("extra", "")
                    )
                )
            }
        }
        // Legacy flat fields fallback: a single config saved by old web/desktop.
        if (profiles.isEmpty()) {
            val cfg = obj.optString("config", "")
            if (cfg.isNotBlank()) {
                val t = when (mode.lowercase()) {
                    "wireguard" -> "wireguard"
                    "openvpn" -> "openvpn"
                    else -> inspectVpnConfig(cfg).type.takeIf { it != "unknown" } ?: "openvpn"
                }
                profiles.add(VpnProfile("legacy", "Legacy config", t, cfg, obj.optString("proxyUser", ""), obj.optString("proxyPass", "")))
            }
        }

        var proto = ""
        var host = ""
        var port = ""
        var server = ""
        var user = ""
        var pass = ""
        val px = obj.optJSONObject("proxy")
        if (px != null) {
            proto = px.optString("protocol", "http")
            host = px.optString("host", "")
            port = px.optString("port", "")
            server = px.optString("server", "")
            user = px.optString("username", "")
            pass = px.optString("password", "")
        }
        if (host.isBlank()) {
            val flatServer = obj.optString("proxyServer", "")
            if (flatServer.isNotBlank()) {
                server = flatServer
                val m = Regex("""^(?:(https?|socks5)://)?([^:/]+)(?::(\d+))?""", RegexOption.IGNORE_CASE).find(flatServer)
                if (m != null) {
                    if (m.groupValues[1].isNotBlank()) proto = m.groupValues[1].lowercase()
                    host = m.groupValues[2]
                    port = m.groupValues[3]
                }
                user = obj.optString("proxyUser", "")
                pass = obj.optString("proxyPass", "")
            }
        }
        if (server.isBlank() && host.isNotBlank() && port.isNotBlank()) {
            server = "${proto.ifBlank { "http" }}://$host:$port"
        }

        // lastTest / lastRun: pick the newer by `at` (web vpnRenderLiveResult does the same).
        val lastTest = listOfNotNull(parseVpnTest(obj.optJSONObject("lastTest")), parseVpnTest(obj.optJSONObject("lastRun")))
            .maxByOrNull { it.at }

        VpnState(
            mode = mode,
            keepProxy = obj.optBoolean("keepProxy", false),
            activeProfileId = obj.optString("activeProfileId", ""),
            profiles = profiles,
            lastTest = lastTest,
            proxyProtocol = proto,
            proxyHost = host,
            proxyPort = port,
            proxyServer = server,
            proxyUser = user,
            proxyPass = pass
        )
    }

    suspend fun saveVpnProfile(settings: AppSettings, profile: VpnProfile): Boolean {
        val body = JSONObject().apply {
            put("name", profile.name)
            put("type", profile.type)
            put("config", profile.config)
            put("username", profile.username)
            put("password", profile.password)
            put("extra", profile.extra)
            put("updatedAt", System.currentTimeMillis())
        }.toString()
        return fbPut(settings, "dashboardSettings/vpn/profiles/${profile.id}", body)
    }

    suspend fun deleteVpnProfile(settings: AppSettings, id: String): Boolean {
        return fbDelete(settings, "dashboardSettings/vpn/profiles/$id")
    }

    suspend fun activateVpnProfile(settings: AppSettings, id: String, mode: String): Boolean {
        val body = JSONObject().apply {
            put("activeProfileId", id)
            put("mode", mode)
        }.toString()
        return fbPatch(settings, "dashboardSettings/vpn", body)
    }

    suspend fun saveVpnTestRunning(settings: AppSettings, profileName: String): Boolean {
        val body = JSONObject().apply {
            put("lastTest", JSONObject().apply {
                put("status", "running")
                put("stage", "connecting")
                put("at", System.currentTimeMillis())
                put("profileName", profileName)
            })
        }.toString()
        return fbPatch(settings, "dashboardSettings/vpn", body)
    }

    /**
     * Live Sync bookmarklet — port of web buildLiveSyncBookmarkletCode (compact).
     * The returned javascript: URL is pasted as a bookmark; when clicked on a
     * contributor dashboard it PATCHes that site's live earnings into Firebase.
     * Same endpoints/fields as web: shutterstock /api/next/v2/earnings/...,
     * freepik /xhr/stats, adobe /en/user/statistics/overview,
     * pond5 /ajax/user/balance, vecteezy /api/v1/finance/account_summaries.
     */
    fun buildLiveSyncBookmarklet(firebaseUrl: String, firebaseSecret: String): String {
        val fbBase = firebaseUrl.trim().trimEnd('/')
        val authQ = if (firebaseSecret.isBlank()) "" else "?auth=" + URLEncoder.encode(firebaseSecret, "UTF-8")
        val fn = """async function(fbBase, authQ) {
  var h = location.hostname.toLowerCase();
  var note = function(m) {
    var d = document.createElement("div");
    d.textContent = m;
    d.style.cssText = "position:fixed;bottom:20px;right:20px;z-index:999999;background:#111;color:#FFD400;border:2px solid #FFD400;padding:12px 18px;border-radius:12px;font-family:system-ui,sans-serif;font-weight:700;font-size:13px;box-shadow:0 12px 30px rgba(0,0,0,.5)";
    document.body.appendChild(d);
    setTimeout(function() { d.remove(); }, 4500);
  };
  var patch = async function(path, obj) {
    var r = await fetch(fbBase + "/" + path + ".json" + authQ, { method: "PATCH", headers: { "Content-Type": "application/json" }, body: JSON.stringify(obj) });
    if (!r.ok) throw new Error("Firebase HTTP " + r.status);
  };
  try {
    var nowIso = new Date().toISOString();
    if (h.indexOf("shutterstock.com") !== -1) {
      note("⚡ Syncing Shutterstock earnings...");
      var hdr = await fetch("/api/next/v2/earnings/header", { credentials: "include" }).then(function(r) { return r.json(); });
      var summ = await fetch("/api/next/v2/earnings/summary", { credentials: "include" }).then(function(r) { return r.json(); }).catch(function() { return {}; });
      var unpaid = Number(hdr.unpaid_earnings != null ? hdr.unpaid_earnings : (hdr.unpaid != null ? hdr.unpaid : (summ.unpaid || 0)));
      var month = Number(summ.current_month_earnings != null ? summ.current_month_earnings : (summ.currentMonth != null ? summ.currentMonth : (hdr.current_month || 0)));
      var lifetime = Number(hdr.lifetime_earnings != null ? hdr.lifetime_earnings : (hdr.lifetime != null ? hdr.lifetime : (summ.lifetime != null ? summ.lifetime : unpaid)));
      var dl = Number(hdr.unpaid_downloads != null ? hdr.unpaid_downloads : (hdr.total_downloads != null ? hdr.total_downloads : (summ.downloads || 0)));
      await patch("earnings/shutterstock", { unpaid: unpaid, currentMonth: month, lifetime: lifetime, unpaidDownloads: dl, totalDownloads: dl, updatedAt: nowIso, source: "browser_bookmarklet" });
      await patch("earnings/summary", { updatedAt: nowIso });
      note("✅ Synced Shutterstock ($" + unpaid.toFixed(2) + " unpaid) to Automation Hub!");
    } else if (h.indexOf("magnific.com") !== -1 || h.indexOf("freepik.com") !== -1) {
      note("⚡ Syncing Freepik earnings...");
      var end = nowIso.slice(0, 10);
      var stDate = new Date(Date.now() - 13 * 86400000).toISOString().slice(0, 10);
      var st = await fetch("/xhr/stats?format=daily&license=all&typeFile=all&dateStart=" + stDate + "&dateEnd=" + end, { credentials: "include", headers: { "X-Requested-With": "XMLHttpRequest" } }).then(function(r) { return r.json(); });
      var tot = (st.meta && st.meta.totals) || {};
      var bal = Number(tot.balance || 0), rev = Number(tot.revenue || 0), dl2 = Number(tot.totalDownloads || 0);
      await patch("earnings/freepik", { balance: bal, monthEarnings: rev, totalEarnings: Math.max(bal, rev), downloads: dl2, updatedAt: nowIso, source: "browser_bookmarklet" });
      await patch("earnings/summary", { updatedAt: nowIso });
      note("✅ Synced Freepik ($" + bal.toFixed(2) + ") to Automation Hub!");
    } else if (h.indexOf("stock.adobe.com") !== -1) {
      note("⚡ Syncing Adobe Stock earnings...");
      var ov = await fetch("/en/user/statistics/overview", { credentials: "include" }).then(function(r) { return r.json(); });
      var avail = Number(ov.available_earnings != null ? ov.available_earnings : (ov.available || 0));
      var yr = Number(ov.yearly_earnings != null ? ov.yearly_earnings : (ov.yearlyEarnings || 0));
      var dl3 = Number(ov.yearly_downloads != null ? ov.yearly_downloads : (ov.downloads || 0));
      await patch("earnings/adobe", { available: avail, yearlyEarnings: yr, yearlyDownloads: dl3, updatedAt: nowIso, source: "browser_bookmarklet" });
      await patch("earnings/summary", { updatedAt: nowIso });
      note("✅ Synced Adobe Stock ($" + avail.toFixed(2) + ") to Automation Hub!");
    } else if (h.indexOf("pond5.com") !== -1) {
      note("⚡ Syncing Pond5 earnings...");
      var b = await fetch("/ajax/user/balance", { credentials: "include" }).then(function(r) { return r.json(); });
      var bal2 = Number(b.balance != null ? b.balance : (b.available || 0));
      await patch("earnings/pond5", { balance: bal2, updatedAt: nowIso, source: "browser_bookmarklet" });
      await patch("earnings/summary", { updatedAt: nowIso });
      note("✅ Synced Pond5 ($" + bal2.toFixed(2) + ") to Automation Hub!");
    } else if (h.indexOf("vecteezy.com") !== -1) {
      note("⚡ Syncing Vecteezy earnings...");
      var s = await fetch("/api/v1/finance/account_summaries", { credentials: "include" }).then(function(r) { return r.json(); });
      var acct = Array.isArray(s) ? (s[0] || {}) : (s || {});
      var bal3 = Number((acct.unpaid && acct.unpaid.cents) || 0) / 1000000;
      await patch("earnings/vecteezy", { balance: Math.round(bal3 * 100) / 100, updatedAt: nowIso, source: "browser_bookmarklet" });
      await patch("earnings/summary", { updatedAt: nowIso });
      note("✅ Synced Vecteezy ($" + bal3.toFixed(2) + ") to Automation Hub!");
    } else {
      note("⚠️ Open Shutterstock, Freepik, Adobe Stock, Pond5, or Vecteezy dashboard first!");
    }
  } catch (e) {
    note("❌ Sync error: " + (e && e.message ? e.message : e));
  }
}"""
        return "javascript:(" + fn + ")(" + JSONObject.quote(fbBase) + "," + JSONObject.quote(authQ) + ");"
    }
}
