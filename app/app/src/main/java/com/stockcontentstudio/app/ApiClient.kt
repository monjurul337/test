package com.stockcontentstudio.app

import android.util.Base64
import com.goterl.lazysodium.LazySodiumAndroid
import com.goterl.lazysodium.SodiumAndroid
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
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
    val contentSplits: List<ContentSplit>,
    val contentSplitsBySite: Map<String, List<ContentSplit>> = emptyMap(),
    val portfolioTotals: Triple<Int, Int, Int>,
    val portfolioBySite: Map<String, Triple<Int, Int, Int>> = emptyMap(),
    val portfolioItems: List<PortfolioItem>,
    val payouts: List<PayoutItem>,
    val rawJson: String = "{}",
    val alertsUnread: Int = 0,
    val healthBad: Int = 0,
    val monthlyGoal: Double = 0.0
)

object ApiClient {
    private val http = OkHttpClient.Builder()
        .connectTimeout(10, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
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
        val folderPref = settings.r2Folder.trim().trim('/').let { if (it.isNotEmpty()) "$it/" else "" }
        val r2Key = "${folderPref}uploads/${System.currentTimeMillis()}_$safeName"
        val base = settings.r2WorkerUrl.trim().trimEnd('/')
        val url = "$base/$r2Key"
        val chunkSz = 25 * 1024 * 1024
        if (bytes.size > 50 * 1024 * 1024) {
            val createBody = JSONObject().apply {
                put("key", r2Key); put("contentType", mimeType)
            }.toString()
            val cRb = Request.Builder().url("$base/_mp/create").post(createBody.toRequestBody(JSON_MT))
            if (settings.r2AuthToken.isNotBlank()) cRb.header("X-Auth-Token", settings.r2AuthToken)
            val uploadId = http.newCall(cRb.build()).execute().use { res ->
                if (!res.isSuccessful) throw RuntimeException("R2 Multipart init HTTP ${res.code}")
                JSONObject(res.body?.string() ?: "{}").getString("uploadId")
            }
            val parts = JSONArray()
            var offset = 0
            var partNum = 1
            while (offset < bytes.size) {
                val end = minOf(offset + chunkSz, bytes.size)
                val slice = bytes.copyOfRange(offset, end)
                val pUrl = "$base/_mp/part?key=${URLEncoder.encode(r2Key, "UTF-8")}&uploadId=${URLEncoder.encode(uploadId, "UTF-8")}&partNumber=$partNum"
                val pRb = Request.Builder().url(pUrl).put(slice.toRequestBody("application/octet-stream".toMediaType()))
                if (settings.r2AuthToken.isNotBlank()) pRb.header("X-Auth-Token", settings.r2AuthToken)
                http.newCall(pRb.build()).execute().use { res ->
                    if (!res.isSuccessful) throw RuntimeException("R2 Part $partNum HTTP ${res.code}")
                    parts.put(JSONObject(res.body?.string() ?: "{}"))
                }
                offset = end
                partNum++
            }
            val doneBody = JSONObject().apply {
                put("key", r2Key); put("uploadId", uploadId); put("parts", parts)
            }.toString()
            val dRb = Request.Builder().url("$base/_mp/complete").post(doneBody.toRequestBody(JSON_MT))
            if (settings.r2AuthToken.isNotBlank()) dRb.header("X-Auth-Token", settings.r2AuthToken)
            http.newCall(dRb.build()).execute().use { res ->
                if (!res.isSuccessful) throw RuntimeException("R2 Multipart complete HTTP ${res.code}")
            }
            return@withContext r2Key to url
        }
        val rb = Request.Builder().url(url).put(bytes.toRequestBody(mimeType.toMediaType()))
        if (settings.r2AuthToken.isNotBlank()) rb.header("X-Auth-Token", settings.r2AuthToken)
        http.newCall(rb.build()).execute().use { res ->
            if (!res.isSuccessful) throw RuntimeException("R2 HTTP ${res.code}: ${res.body?.string()?.take(140)}")
        }
        r2Key to url
    }

    suspend fun uploadUriToR2(
        ctx: android.content.Context,
        settings: AppSettings,
        uri: android.net.Uri,
        fileName: String,
        mimeType: String
    ): Triple<String, String, Long> = withContext(Dispatchers.IO) {
        val totalSize = ctx.contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length } ?: -1L
        if (totalSize in 0..(12L * 1024L * 1024L)) {
            val bytes = ctx.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                ?: throw RuntimeException("Cannot read file")
            val (k, u) = uploadToR2(settings, fileName, bytes, mimeType)
            return@withContext Triple(k, u, bytes.size.toLong())
        }
        val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
        val folderPref = settings.r2Folder.trim().trim('/').let { if (it.isNotEmpty()) "$it/" else "" }
        val r2Key = "${folderPref}uploads/${System.currentTimeMillis()}_$safeName"
        val r2Base = settings.r2WorkerUrl.trim().trimEnd('/')
        val finalUrl = "$r2Base/$r2Key"
        val createBody = JSONObject().apply {
            put("key", r2Key); put("contentType", mimeType)
        }.toString()
        val cRb = Request.Builder().url("$r2Base/_mp/create").post(createBody.toRequestBody(JSON_MT))
        if (settings.r2AuthToken.isNotBlank()) cRb.header("X-Auth-Token", settings.r2AuthToken)
        val uploadId = http.newCall(cRb.build()).execute().use { res ->
            if (!res.isSuccessful) throw RuntimeException("R2 Multipart init HTTP ${res.code}")
            JSONObject(res.body?.string() ?: "{}").getString("uploadId")
        }
        val chunkSz = 8 * 1024 * 1024
        val parallelBatch = 4
        val partsMap = mutableMapOf<Int, JSONObject>()
        var partNum = 1
        var uploadedBytes = 0L
        ctx.contentResolver.openInputStream(uri)?.use { inp ->
            while (true) {
                val batch = mutableListOf<Pair<Int, ByteArray>>()
                for (b in 0 until parallelBatch) {
                    val buf = ByteArray(chunkSz)
                    var filled = 0
                    while (filled < chunkSz) {
                        val n = inp.read(buf, filled, chunkSz - filled)
                        if (n == -1) break
                        filled += n
                    }
                    if (filled == 0) break
                    val slice = if (filled == chunkSz) buf else buf.copyOf(filled)
                    batch.add(partNum to slice)
                    uploadedBytes += filled
                    partNum++
                }
                if (batch.isEmpty()) break
                val results = coroutineScope {
                    batch.map { (pn, slice) ->
                        async(Dispatchers.IO) {
                            val pUrl = "$r2Base/_mp/part?key=${URLEncoder.encode(r2Key, "UTF-8")}&uploadId=${URLEncoder.encode(uploadId, "UTF-8")}&partNumber=$pn"
                            var lastErr: Exception? = null
                            for (attempt in 1..3) {
                                try {
                                    val pRb = Request.Builder().url(pUrl).put(slice.toRequestBody("application/octet-stream".toMediaType()))
                                    if (settings.r2AuthToken.isNotBlank()) pRb.header("X-Auth-Token", settings.r2AuthToken)
                                    val jsonObj = http.newCall(pRb.build()).execute().use { res ->
                                        if (!res.isSuccessful) throw RuntimeException("R2 Part $pn HTTP ${res.code}")
                                        JSONObject(res.body?.string() ?: "{}")
                                    }
                                    return@async pn to jsonObj
                                } catch (e: Exception) {
                                    lastErr = e
                                }
                            }
                            throw lastErr ?: RuntimeException("R2 Part $pn failed")
                        }
                    }.awaitAll()
                }
                results.forEach { (pn, obj) -> partsMap[pn] = obj }
            }
        } ?: throw RuntimeException("Cannot open file stream")
        val parts = JSONArray()
        partsMap.keys.sorted().forEach { pn -> parts.put(partsMap[pn]) }
        val doneBody = JSONObject().apply {
            put("key", r2Key); put("uploadId", uploadId); put("parts", parts)
        }.toString()
        val dRb = Request.Builder().url("$r2Base/_mp/complete").post(doneBody.toRequestBody(JSON_MT))
        if (settings.r2AuthToken.isNotBlank()) dRb.header("X-Auth-Token", settings.r2AuthToken)
        http.newCall(dRb.build()).execute().use { res ->
            if (!res.isSuccessful) throw RuntimeException("R2 Multipart complete HTTP ${res.code}")
        }
        Triple(r2Key, finalUrl, uploadedBytes)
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
        val nodeResults = coroutineScope {
            AppCatalog.allQueueNodes.map { node ->
                async { node to runCatching { fbGet(settings, node) }.getOrNull() }
            }.awaitAll()
        }
        for ((node, raw) in nodeResults) {
            if (raw == null) continue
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
                        scheduledDate = it.optString("scheduledDate", ""),
                        retryCount = it.optInt("retryCount", 0),
                        createdAt = it.optLong("createdAt", 0L),
                        fileFormat = it.optString("fileFormat", ""),
                        fileSize = it.optString("fileSize", ""),
                        siteStatuses = srMap,
                        siteErrors = errMap,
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
            val sumObj = root?.optJSONObject("summary")
            val gTs = root?.optString("updatedAt", "")?.ifBlank { null }
                ?: root?.optString("syncedAt", "")?.ifBlank { null }
                ?: root?.optString("lastUpdated", "")?.ifBlank { null }
                ?: root?.optString("timestamp", "")?.ifBlank { null }
                ?: sumObj?.optString("updatedAt", "")?.ifBlank { null }
                ?: ""
            val sTs = sub?.optString("updatedAt", "")?.ifBlank { null }
                ?: sub?.optString("syncedAt", "")?.ifBlank { null }
                ?: sub?.optString("lastUpdated", "")?.ifBlank { null }
                ?: sub?.optString("timestamp", "")?.ifBlank { null }
                ?: gTs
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
                updatedAt = sTs,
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

        val splits = mutableListOf<ContentSplit>()
        val ctObj = root?.optJSONObject("byContentType")
        if (ctObj != null) {
            val ck = ctObj.keys()
            while (ck.hasNext()) {
                val k = ck.next()
                val sub = ctObj.optJSONObject(k) ?: continue
                val amt = sub.optDouble("amount", 0.0).let { if (it.isNaN()) 0.0 else it }
                val dl = sub.optInt("downloads", 0)
                if (amt > 0.0 || dl > 0) splits.add(ContentSplit(k.uppercase(), amt, dl))
            }
        }

        val splitsBySite = linkedMapOf<String, List<ContentSplit>>()
        AppCatalog.platforms.forEach { p ->
            val pCtObj = root?.optJSONObject(p.id)?.optJSONObject("byContentType")
            if (pCtObj != null) {
                val pList = mutableListOf<ContentSplit>()
                val pk = pCtObj.keys()
                while (pk.hasNext()) {
                    val k = pk.next()
                    val sub = pCtObj.optJSONObject(k) ?: continue
                    val amt = sub.optDouble("amount", 0.0).let { if (it.isNaN()) 0.0 else it }
                    val dl = sub.optInt("downloads", 0)
                    if (amt > 0.0 || dl > 0) pList.add(ContentSplit(k.uppercase(), amt, dl))
                }
                splitsBySite[p.id] = pList.sortedByDescending { it.amount }
            }
        }

        val psObj = root?.optJSONObject("portfolioStatus")
        val psTot = psObj?.optJSONObject("totals")
        val portfolioTotals = Triple(
            psTot?.optInt("approved", 0) ?: 0,
            psTot?.optInt("pending", 0) ?: 0,
            psTot?.optInt("rejected", 0) ?: 0
        )
        val portfolioBySite = linkedMapOf<String, Triple<Int, Int, Int>>()
        val psBySiteObj = psObj?.optJSONObject("bySite")
        if (psBySiteObj != null) {
            val sks = psBySiteObj.keys()
            while (sks.hasNext()) {
                val sk = sks.next()
                val sv = psBySiteObj.optJSONObject(sk) ?: continue
                portfolioBySite[sk.lowercase()] = Triple(
                    sv.optInt("approved", 0),
                    sv.optInt("pending", 0),
                    sv.optInt("rejected", 0)
                )
            }
        }
        val pItems = mutableListOf<PortfolioItem>()
        val pArr = psObj?.optJSONArray("items")
        if (pArr != null) {
            for (i in 0 until minOf(pArr.length(), 40)) {
                val o = pArr.optJSONObject(i) ?: continue
                pItems.add(
                    PortfolioItem(
                        platform = o.optString("platform", ""),
                        status = o.optString("status", "").lowercase(),
                        title = o.optString("title", "Asset"),
                        mediaType = o.optString("mediaType", ""),
                        reason = o.optString("reason", "")
                    )
                )
            }
        }

        val payList = mutableListOf<PayoutItem>()
        val payArr = root?.optJSONArray("payouts") ?: root?.optJSONArray("payments")
        if (payArr != null) {
            for (i in 0 until minOf(payArr.length(), 25)) {
                val o = payArr.optJSONObject(i) ?: continue
                payList.add(
                    PayoutItem(
                        platform = o.optString("platform", ""),
                        date = o.optString("date", ""),
                        amount = o.optDouble("amount", 0.0).let { if (it.isNaN()) 0.0 else it },
                        status = o.optString("status", "Paid"),
                        method = o.optString("method", "")
                    )
                )
            }
        }

        // v3.0.27: alerts + session health + monthly goal (guarded reads).
        var alertsUnread = 0
        val alertsArr = root?.optJSONArray("alerts")
        if (alertsArr != null) {
            for (i in 0 until alertsArr.length()) {
                val o = alertsArr.optJSONObject(i) ?: continue
                if (!o.optBoolean("read", false)) alertsUnread++
            }
        }
        var healthBad = 0
        val healthObj = root?.optJSONObject("health")
        if (healthObj != null) {
            val keys = healthObj.keys()
            while (keys.hasNext()) {
                val h = healthObj.optJSONObject(keys.next()) ?: continue
                if (h.optString("status", "") == "login_failed") healthBad++
            }
        }
        var monthlyGoal = 0.0
        runCatching {
            val gRaw = fbGet(settings, "dashboardSettings/monthlyGoal")
            monthlyGoal = when {
                gRaw == null -> 0.0
                gRaw.trim().startsWith("{") -> JSONObject(gRaw).optDouble("amount", 0.0)
                else -> gRaw.trim().toDoubleOrNull() ?: 0.0
            }
            if (monthlyGoal.isNaN() || monthlyGoal < 0) monthlyGoal = 0.0
        }
        EarningsBundle(sites, sales, daily, bestSellers, splits.sortedByDescending { it.amount }, splitsBySite, portfolioTotals, portfolioBySite, pItems, payList, raw ?: "{}", alertsUnread, healthBad, monthlyGoal)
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
                        name = r.optString("display_title", "").ifBlank { r.optString("name", "Workflow") },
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

    private fun normalizeGhRepo(raw: String): String {
        var r = raw.trim().removeSuffix(".git").trimEnd('/')
        if ("api.github.com/repos/" in r) {
            r = r.substringAfter("api.github.com/repos/")
        } else if ("github.com/" in r) {
            r = r.substringAfter("github.com/")
        }
        val parts = r.split("/").filter { it.isNotBlank() }
        return if (parts.size >= 2) "${parts[0]}/${parts[1]}" else r
    }

    suspend fun triggerGhWorkflow(settings: AppSettings, workflowFile: String, inputs: Map<String, String>): String = withContext(Dispatchers.IO) {
        val repo = normalizeGhRepo(settings.ghRepo)
        if (repo.isBlank() || settings.ghToken.isBlank()) return@withContext "Save GitHub Repo & PAT Token first"
        val candidates = when (workflowFile) {
            "stock-automation.yml", "main.yml" -> listOf(settings.uploadWorkflow.ifBlank { "main.yml" }, "stock-automation.yml", "main.yml").distinct()
            "stock-earnings.yml" -> listOf(settings.earningsWorkflow.ifBlank { "stock-earnings.yml" }, "stock-earnings.yml", "earnings.yml", settings.uploadWorkflow.ifBlank { "main.yml" }).distinct()
            else -> listOf(workflowFile)
        }
        var lastErr = "HTTP 404"
        for (wf in candidates) {
            val payload = JSONObject().apply {
                put("ref", settings.ghBranch.ifBlank { "main" })
                put("inputs", JSONObject(inputs))
            }
            val req = Request.Builder()
                .url("https://api.github.com/repos/$repo/actions/workflows/$wf/dispatches")
                .header("Authorization", "Bearer ${settings.ghToken}")
                .header("Accept", "application/vnd.github+json")
                .post(payload.toString().toRequestBody(JSON_MT))
                .build()
            val (code, errBody) = http.newCall(req).execute().use { res ->
                res.code to (res.body?.string()?.take(140) ?: "")
            }
            if (code == 204 || code in 200..299) return@withContext "OK"
            lastErr = "HTTP $code: $errBody"
            if (code != 404) break
        }
        lastErr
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


    private var geminiKeyIdx = 0

    private fun parseGeminiKeys(raw: String): List<String> =
        raw.split('\n', ',', ';', ' ', '\t').map { it.trim() }.filter { it.length > 10 }.distinct()

    suspend fun testGeminiKey(settings: AppSettings): String = withContext(Dispatchers.IO) {
        val keys = parseGeminiKeys(settings.geminiApiKey)
        if (keys.isEmpty()) return@withContext "No Gemini API Key saved"
        var valid = 0
        for (k in keys) {
            val url = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash?key=${URLEncoder.encode(k, "UTF-8")}"
            val req = Request.Builder().url(url).get().build()
            runCatching {
                http.newCall(req).execute().use { res -> if (res.isSuccessful) valid++ }
            }
        }
        if (valid > 0) "✅ $valid/${keys.size} Gemini key(s) valid (Multi-Key ready)" else "❌ 0/${keys.size} Gemini keys valid"
    }

    suspend fun generateAiMetadata(settings: AppSettings, fileName: String, contentType: String): Triple<String, String, List<String>> = withContext(Dispatchers.IO) {
        val keys = parseGeminiKeys(settings.geminiApiKey)
        if (keys.isEmpty()) throw RuntimeException("Set Gemini API Key(s) in Control tab first")
        val prompt = """
            Generate commercial microstock SEO metadata for a $contentType file named "$fileName".
            Return STRICT JSON only: {"title":"...","description":"...","keywords":["k1","k2",...]}
            Rules:
            - Title: strictly 60-80 chars (NEVER exceed 80 chars), natural commercial English, zero brand/trademark/file-extension words.
            - Keywords: 30-40 single/short English terms ordered by 3-tier priority (1-10 core subject, 11-25 concept/use-case, 26-40 style/mood, NEVER exceed 40).
            - Zero trademarks (no Adobe, Shutterstock, Freepik, EPS, 4K, HD, royalty free).
        """.trimIndent()
        val body = JSONObject().apply {
            put("contents", JSONArray().put(JSONObject().put("parts", JSONArray().put(JSONObject().put("text", prompt)))))
            put("generationConfig", JSONObject().put("responseMimeType", "application/json"))
        }.toString()
        var lastErr = "Gemini failed"
        for (attempt in keys.indices) {
            val k = keys[(geminiKeyIdx + attempt) % keys.size]
            val url = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${URLEncoder.encode(k, "UTF-8")}"
            val req = Request.Builder().url(url).post(body.toRequestBody(JSON_MT)).build()
            try {
                http.newCall(req).execute().use { res ->
                    if (res.isSuccessful) {
                        geminiKeyIdx = (geminiKeyIdx + attempt + 1) % keys.size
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
                        val cleanTitle = if (title.length <= 80) title else title.take(80).let { c -> val sp = c.lastIndexOf(' '); if (sp >= 52) c.substring(0, sp) else c }.trim()
                        return@withContext Triple(cleanTitle, desc, AppCatalog.sanitizeKeywords(kws))
                    } else {
                        lastErr = "Gemini HTTP ${res.code}"
                    }
                }
            } catch (e: Exception) {
                lastErr = e.message ?: "Gemini network/parse error"
            }
        }
        throw RuntimeException(lastErr)
    }
}
