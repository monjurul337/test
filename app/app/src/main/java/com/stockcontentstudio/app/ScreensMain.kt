package com.stockcontentstudio.app

import android.net.Uri
import android.provider.OpenableColumns
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.util.*

private fun dhakaGreeting(): String {
    val hr = Calendar.getInstance(TimeZone.getTimeZone("Asia/Dhaka")).get(Calendar.HOUR_OF_DAY)
    return when {
        hr in 5..11 -> "Good morning"
        hr in 12..16 -> "Good afternoon"
        hr in 17..20 -> "Good evening"
        else -> "Good night"
    }
}

private fun queryDisplayName(ctx: android.content.Context, uri: Uri): String {
    ctx.contentResolver.query(uri, null, null, null, null)?.use { c ->
        val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
        if (idx >= 0 && c.moveToFirst()) return c.getString(idx) ?: "asset"
    }
    return uri.lastPathSegment?.substringAfterLast('/') ?: "asset"
}

@Composable
fun HomeTab(
    palette: HubPalette,
    siteEarnings: List<SiteEarning>,
    queueItems: List<QueueItem>,
    scheduleEnabled: Boolean,
    scheduleTime: String,
    dailyLimit: Int,
    onOpenUpload: () -> Unit,
    onOpenEarnings: () -> Unit
) {
    val totalAvail = siteEarnings.sumOf { it.available }
    val pendingCnt = queueItems.count { it.status == "pending" || it.status == "partial_failed" }
    val countdown = remember(scheduleTime) { computeDhakaCountdown(scheduleTime, System.currentTimeMillis()) }

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(22.dp))
                    .background(Brush.linearGradient(listOf(palette.heroStart, palette.heroEnd)))
                    .border(1.dp, Color(0x33FFC928), RoundedCornerShape(22.dp))
                    .padding(16.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(dhakaGreeting(), color = palette.gold, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        Text("Automation Hub", color = Color.White, fontSize = 21.sp, fontWeight = FontWeight.ExtraBold)
                        Text("$pendingCnt pending in queue", color = Color(0xFFBDB49B), fontSize = 12.sp)
                        Spacer(Modifier.height(12.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button(
                                onClick = onOpenUpload,
                                colors = ButtonDefaults.buttonColors(containerColor = palette.gold, contentColor = Color.Black),
                                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp),
                                shape = RoundedCornerShape(12.dp)
                            ) {
                                Text("+ Upload Files", fontWeight = FontWeight.ExtraBold, fontSize = 12.sp)
                            }
                            OutlinedButton(
                                onClick = onOpenEarnings,
                                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp),
                                shape = RoundedCornerShape(12.dp)
                            ) {
                                Text("View Earnings", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 12.sp)
                            }
                        }
                    }
                    DhakaOrbitalClock(gold = palette.gold)
                }
                Spacer(Modifier.height(12.dp))
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(Color(0x22FFFFFF))
                        .padding(horizontal = 12.dp, vertical = 7.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = if (scheduleEnabled) "⏰ Auto: ON · in $countdown" else "⏸ Auto: OFF",
                        color = if (scheduleEnabled) Color(0xFF34D399) else Color(0xFFFBBF24),
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold
                    )
                    Text("$scheduleTime Dhaka · $dailyLimit/day", color = Color(0xFFE5DFCE), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }

        item {
            HubCard(palette = palette) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("💰 Stock Earnings", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                    Text(
                        "Open Earnings ›",
                        color = palette.gold,
                        fontWeight = FontWeight.Bold,
                        fontSize = 12.sp,
                        modifier = Modifier.clickable { onOpenEarnings() }
                    )
                }
                Spacer(Modifier.height(10.dp))
                siteEarnings.take(4).chunked(2).forEach { row ->
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        row.forEach { se ->
                            val pct = ((se.available / se.threshold) * 100.0).coerceIn(0.0, 100.0).toInt()
                            val pColor = AppCatalog.platforms.firstOrNull { it.id == se.id }?.color ?: palette.gold
                            Column(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(14.dp))
                                    .background(palette.cardAlt)
                                    .border(1.dp, palette.border, RoundedCornerShape(14.dp))
                                    .padding(10.dp)
                            ) {
                                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                    Text(se.name, color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                                    Text("$pct%", color = pColor, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold)
                                }
                                Spacer(Modifier.height(4.dp))
                                Text(String.format(Locale.US, "$%.2f", se.available), color = palette.text, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold)
                                Text("${se.downloads} sales · min $${se.threshold.toInt()}", color = palette.muted, fontSize = 10.sp)
                            }
                        }
                        if (row.size == 1) Spacer(Modifier.weight(1f))
                    }
                    Spacer(Modifier.height(8.dp))
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(palette.goldSoft)
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Text("All accounts available", color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    Text(String.format(Locale.US, "$%.2f", totalAvail), color = palette.gold, fontSize = 14.sp, fontWeight = FontWeight.ExtraBold)
                }
            }
        }

        item {
            HubCard(palette = palette) {
                Text("📦 Recently Added in Queue", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Spacer(Modifier.height(8.dp))
                if (queueItems.isEmpty()) {
                    Text("No files in queue yet.", color = palette.muted, fontSize = 12.sp)
                } else {
                    queueItems.take(5).forEach { q ->
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp).clickable { onOpenUpload() },
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            if (q.thumbUrl.isNotBlank()) {
                                AsyncImage(
                                    model = q.thumbUrl,
                                    contentDescription = q.fileName,
                                    contentScale = ContentScale.Crop,
                                    modifier = Modifier.size(40.dp).clip(RoundedCornerShape(8.dp)).background(palette.cardAlt)
                                )
                            }
                            Column(modifier = Modifier.weight(1f)) {
                                Text(q.title.ifBlank { q.fileName }, color = palette.text, fontSize = 13.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Text(q.contentType, color = palette.muted, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                                    SeoScorePill(q.title, q.keywords, palette)
                                }
                            }
                            StatusPill(q.status, palette)
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun EarningsTab(
    palette: HubPalette,
    siteEarnings: List<SiteEarning>,
    recentSales: List<SaleItem>,
    dailyPoints: List<DailyPoint>,
    bestSellers: List<SaleItem>
) {
    var filterSite by remember { mutableStateOf("all") }
    val filteredSites = remember(siteEarnings, filterSite) {
        if (filterSite == "all") siteEarnings else siteEarnings.filter { it.id == filterSite }
    }
    val filteredSales = remember(recentSales, filterSite) {
        if (filterSite == "all") recentSales else recentSales.filter { it.platform.contains(filterSite, ignoreCase = true) }
    }
    val totalAvail = filteredSites.sumOf { it.available }
    val totalMonth = filteredSites.sumOf { it.month }
    val totalAll = filteredSites.sumOf { it.total }
    val totalDl = filteredSites.sumOf { it.downloads }

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                FilterChip(selected = filterSite == "all", onClick = { filterSite = "all" }, label = { Text("All Platforms", fontSize = 11.sp) })
                siteEarnings.forEach { se ->
                    FilterChip(selected = filterSite == se.id, onClick = { filterSite = se.id }, label = { Text(se.name, fontSize = 11.sp) })
                }
            }
        }
        item {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                KpiMiniCard("Payable Balance", String.format(Locale.US, "$%.2f", totalAvail), palette, Modifier.weight(1f))
                KpiMiniCard("This Month", String.format(Locale.US, "$%.2f", totalMonth), palette, Modifier.weight(1f))
            }
        }
        item {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                KpiMiniCard("Total Revenue", String.format(Locale.US, "$%.2f", totalAll), palette, Modifier.weight(1f))
                KpiMiniCard("Downloads", "$totalDl", palette, Modifier.weight(1f))
            }
        }
        item {
            HubCard(palette = palette) {
                Text("📊 Daily Overview (Stacked)", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Spacer(Modifier.height(10.dp))
                DailyStackedBarChart(dailyPoints, palette)
            }
        }
        item {
            HubCard(palette = palette) {
                Text("🏦 Payout Threshold Progress", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Spacer(Modifier.height(10.dp))
                filteredSites.forEach { se ->
                    val frac = (se.available / se.threshold).toFloat().coerceIn(0f, 1f)
                    val pColor = AppCatalog.platforms.firstOrNull { it.id == se.id }?.color ?: palette.gold
                    Column(modifier = Modifier.padding(vertical = 6.dp)) {
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                            Text(se.name, color = palette.text, fontWeight = FontWeight.Bold, fontSize = 13.sp)
                            Text(
                                String.format(Locale.US, "$%.2f / $%.0f (%d%%)", se.available, se.threshold, (frac * 100).toInt()),
                                color = palette.muted, fontSize = 12.sp, fontWeight = FontWeight.SemiBold
                            )
                        }
                        Spacer(Modifier.height(4.dp))
                        LinearProgressIndicator(
                            progress = { frac },
                            modifier = Modifier.fillMaxWidth().height(7.dp).clip(RoundedCornerShape(4.dp)),
                            color = pColor,
                            trackColor = palette.border
                        )
                    }
                }
            }
        }
        if (bestSellers.isNotEmpty()) {
            item {
                HubCard(palette = palette) {
                    Text("🏆 Best Sellers & Top Niches", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                    Spacer(Modifier.height(8.dp))
                    bestSellers.forEach { b ->
                        Row(modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(b.title, color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text("${b.platform} · ×${b.count} sales", color = palette.muted, fontSize = 11.sp)
                            }
                            Text(String.format(Locale.US, "$%.2f", b.amount), color = palette.gold, fontWeight = FontWeight.ExtraBold, fontSize = 13.sp)
                        }
                    }
                }
            }
        }
        item {
            HubCard(palette = palette) {
                Text("💵 Recent Sales", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Spacer(Modifier.height(8.dp))
                if (filteredSales.isEmpty()) {
                    Text("No sales synced yet. Tap Sync Live Earnings in Control.", color = palette.muted, fontSize = 12.sp)
                } else {
                    filteredSales.take(20).forEach { s ->
                        Row(modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(s.title, color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text("${s.platform} · ${s.date}${if (s.count > 1) " · ×${s.count}" else ""}", color = palette.muted, fontSize = 11.sp)
                            }
                            Text(String.format(Locale.US, "+$%.2f", s.amount), color = palette.green, fontWeight = FontWeight.ExtraBold, fontSize = 13.sp)
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun QueueTab(
    palette: HubPalette,
    settings: AppSettings,
    queueItems: List<QueueItem>,
    lockedSites: Set<String>,
    formatRules: Map<String, Boolean>,
    onRefresh: () -> Unit,
    onNotify: (String) -> Unit
) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()

    var pickedUris by remember { mutableStateOf<List<Uri>>(emptyList()) }
    var contentType by remember { mutableStateOf("VECTOR") }
    var isAi by remember { mutableStateOf(false) }
    var autoConvertVector by remember { mutableStateOf(true) }
    var title by remember { mutableStateOf("") }
    var keywordsText by remember { mutableStateOf("") }
    var uploading by remember { mutableStateOf(false) }
    var aiBusy by remember { mutableStateOf(false) }
    var bulkAiBusy by remember { mutableStateOf(false) }
    var editingItem by remember { mutableStateOf<QueueItem?>(null) }

    val allowed = remember(contentType, isAi, lockedSites, formatRules) {
        AppCatalog.getAllowedPlatforms(contentType, isAi, lockedSites, formatRules)
    }
    var selectedTargets by remember(allowed) { mutableStateOf(allowed) }

    val filePicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNotEmpty()) {
            pickedUris = uris
            val firstName = queryDisplayName(ctx, uris.first())
            contentType = AppCatalog.detectContentType(firstName)
            if (title.isBlank()) title = firstName.substringBeforeLast('.').replace(Regex("[_-]+"), " ")
        }
    }

    val zipPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            scope.launch {
                uploading = true
                runCatching {
                    val bytes = ctx.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: throw RuntimeException("Cannot read ZIP")
                    val pairs = AppCatalog.unpackSmartArchive(bytes)
                    if (pairs.isEmpty()) throw RuntimeException("No valid stock files inside ZIP")
                    var queued = 0
                    for (pair in pairs) {
                        val (r2Key, fileUrl) = ApiClient.uploadToR2(settings, pair.mainName, pair.mainBytes, "application/octet-stream")
                        var previewUrl = ""
                        if (pair.previewBytes != null && pair.previewName != null) {
                            val (_, pUrl) = ApiClient.uploadToR2(settings, pair.previewName, pair.previewBytes, "image/jpeg")
                            previewUrl = pUrl
                        }
                        val ctInfo = AppCatalog.contentTypes.firstOrNull { it.id == pair.contentType } ?: AppCatalog.contentTypes.first()
                        val tList = AppCatalog.getAllowedPlatforms(pair.contentType, isAi, lockedSites, formatRules).toList()
                        val itemTitle = pair.mainName.substringBeforeLast('.').replace(Regex("[_-]+"), " ")
                        val payload = JSONObject().apply {
                            put("fileName", pair.mainName)
                            put("fileUrl", fileUrl)
                            put("r2Key", r2Key)
                            if (previewUrl.isNotBlank()) put("previewUrl", previewUrl)
                            put("title", itemTitle)
                            put("description", itemTitle)
                            put("keywords", JSONArray())
                            put("contentType", pair.contentType)
                            put("fileSize", AppCatalog.formatBytes(pair.mainBytes.size.toLong()))
                            put("fileFormat", pair.mainName.substringAfterLast('.', "").uppercase())
                            put("isAI", isAi)
                            put("autoConvertVector", autoConvertVector)
                            put("targets", JSONArray(tList))
                            put("status", "pending")
                            put("createdAt", System.currentTimeMillis())
                        }
                        ApiClient.fbPost(settings, ctInfo.queueNode, payload.toString())
                        queued++
                    }
                    onNotify("📦 Smart Archive imported $queued asset(s)!")
                    onRefresh()
                }.onFailure { onNotify("Archive import error: ${it.message}") }
                uploading = false
            }
        }
    }

    val kwList = remember(keywordsText) { keywordsText.split(",").map { it.trim() }.filter { it.isNotEmpty() } }

    editingItem?.let { item ->
        EditQueueItemDialog(
            item = item,
            palette = palette,
            settings = settings,
            lockedSites = lockedSites,
            formatRules = formatRules,
            onDismiss = { editingItem = null },
            onSaved = {
                editingItem = null
                onNotify("✅ Updated ${item.fileName}")
                onRefresh()
            },
            onError = { onNotify(it) }
        )
    }

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            HubCard(palette = palette) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text("☁️ Upload & Smart Archive", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                    SeoScorePill(title, kwList, palette)
                }
                Spacer(Modifier.height(10.dp))

                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(
                        enabled = !uploading,
                        onClick = { filePicker.launch(arrayOf("*/*")) },
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(containerColor = palette.cardAlt, contentColor = palette.text),
                        shape = RoundedCornerShape(12.dp)
                    ) {
                        Text(if (pickedUris.isEmpty()) "📁 Files" else "${pickedUris.size} file(s)", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                    }
                    Button(
                        enabled = !uploading,
                        onClick = { zipPicker.launch(arrayOf("application/zip", "application/x-zip-compressed", "*/*")) },
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(containerColor = palette.cardAlt, contentColor = palette.gold),
                        shape = RoundedCornerShape(12.dp)
                    ) {
                        Text("📦 Smart ZIP", fontWeight = FontWeight.Bold, fontSize = 12.sp)
                    }
                }

                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AppCatalog.contentTypes.forEach { ct ->
                        FilterChip(selected = ct.id == contentType, onClick = { contentType = ct.id }, label = { Text(ct.label, fontSize = 11.sp) })
                    }
                }

                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(checked = isAi, onCheckedChange = { isAi = it })
                        Text("AI Generated", color = palette.text, fontSize = 12.sp)
                    }
                    if (contentType == "VECTOR") {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Checkbox(checked = autoConvertVector, onCheckedChange = { autoConvertVector = it })
                            Text("Auto EPS 10", color = palette.text, fontSize = 12.sp)
                        }
                    }
                }

                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AppCatalog.platforms.forEach { p ->
                        val ok = p.id in allowed
                        val sel = ok && p.id in selectedTargets
                        FilterChip(
                            selected = sel,
                            enabled = ok,
                            onClick = { selectedTargets = if (sel) selectedTargets - p.id else selectedTargets + p.id },
                            label = {
                                val suffix = when {
                                    p.id in lockedSites -> " 🔒"
                                    AppCatalog.isFormatPaused(p.id, contentType, formatRules) -> " ⏸"
                                    p.harPending -> " (HAR)"
                                    else -> ""
                                }
                                Text("${p.name}$suffix", fontSize = 11.sp)
                            }
                        )
                    }
                }

                Spacer(Modifier.height(8.dp))
                OutlinedTextField(value = title, onValueChange = { title = it }, label = { Text("Title (Commercial SEO)") }, modifier = Modifier.fillMaxWidth(), singleLine = true)
                Spacer(Modifier.height(6.dp))
                OutlinedTextField(value = keywordsText, onValueChange = { keywordsText = it }, label = { Text("Keywords (comma-separated)") }, modifier = Modifier.fillMaxWidth(), minLines = 2, maxLines = 4)

                Spacer(Modifier.height(10.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(
                        enabled = !aiBusy,
                        onClick = {
                            val fn = if (pickedUris.isNotEmpty()) queryDisplayName(ctx, pickedUris.first()) else title.ifBlank { "vector_design.eps" }
                            scope.launch {
                                aiBusy = true
                                runCatching {
                                    val (t, _, kws) = ApiClient.generateAiMetadata(settings, fn, contentType)
                                    title = t
                                    keywordsText = kws.joinToString(", ")
                                    onNotify("✨ Generated ${kws.size} SEO keywords")
                                }.onFailure { onNotify(it.message ?: "AI failed") }
                                aiBusy = false
                            }
                        },
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(12.dp)
                    ) { Text(if (aiBusy) "Wait..." else "✨ AI Metadata", fontSize = 12.sp, fontWeight = FontWeight.Bold) }

                    Button(
                        enabled = !uploading && pickedUris.isNotEmpty() && selectedTargets.isNotEmpty(),
                        onClick = {
                            scope.launch {
                                uploading = true
                                var done = 0
                                val ctInfo = AppCatalog.contentTypes.firstOrNull { it.id == contentType } ?: AppCatalog.contentTypes.first()
                                val cleanKws = AppCatalog.sanitizeKeywords(kwList)
                                for (u in pickedUris) {
                                    runCatching {
                                        val fname = queryDisplayName(ctx, u)
                                        val mime = ctx.contentResolver.getType(u) ?: "application/octet-stream"
                                        val bytes = ctx.contentResolver.openInputStream(u)?.use { it.readBytes() } ?: throw RuntimeException("Cannot read file")
                                        val (r2Key, fileUrl) = ApiClient.uploadToR2(settings, fname, bytes, mime)
                                        val itemTitle = if (pickedUris.size == 1 && title.isNotBlank()) title.trim() else fname.substringBeforeLast('.').replace(Regex("[_-]+"), " ")
                                        val payload = JSONObject().apply {
                                            put("fileName", fname)
                                            put("fileUrl", fileUrl)
                                            put("r2Key", r2Key)
                                            put("title", itemTitle)
                                            put("description", itemTitle)
                                            put("keywords", JSONArray(cleanKws))
                                            put("contentType", contentType)
                                            put("fileSize", AppCatalog.formatBytes(bytes.size.toLong()))
                                            put("fileFormat", fname.substringAfterLast('.', "").uppercase())
                                            put("isAI", isAi)
                                            put("autoConvertVector", autoConvertVector)
                                            put("targets", JSONArray(selectedTargets.toList()))
                                            put("status", "pending")
                                            put("createdAt", System.currentTimeMillis())
                                        }
                                        ApiClient.fbPost(settings, ctInfo.queueNode, payload.toString())
                                        done++
                                    }.onFailure { onNotify("Upload error: ${it.message}") }
                                }
                                uploading = false
                                pickedUris = emptyList()
                                title = ""
                                keywordsText = ""
                                onNotify("✅ Queued $done file(s)!")
                                onRefresh()
                            }
                        },
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(containerColor = palette.gold, contentColor = Color.Black),
                        shape = RoundedCornerShape(12.dp)
                    ) { Text(if (uploading) "Uploading..." else "Upload Queue", fontSize = 12.sp, fontWeight = FontWeight.ExtraBold) }
                }
            }
        }

        item {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Text("Queue (${queueItems.size})", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    val missingMeta = queueItems.filter { (it.status == "pending" || it.status == "partial_failed") && (it.title.isBlank() || it.keywords.size < 5) }
                    if (missingMeta.isNotEmpty()) {
                        TextButton(
                            enabled = !bulkAiBusy,
                            onClick = {
                                scope.launch {
                                    bulkAiBusy = true
                                    var updated = 0
                                    for (qi in missingMeta) {
                                        runCatching {
                                            val (t, d, kws) = ApiClient.generateAiMetadata(settings, qi.fileName, qi.contentType)
                                            val patch = JSONObject().apply {
                                                put("title", t)
                                                put("description", d)
                                                put("keywords", JSONArray(kws))
                                            }.toString()
                                            ApiClient.fbPatch(settings, "${qi.queueNode}/${qi.id}", patch)
                                            updated++
                                        }
                                    }
                                    bulkAiBusy = false
                                    onNotify("✨ Bulk AI filled $updated/${missingMeta.size} item(s)")
                                    onRefresh()
                                }
                            }
                        ) { Text(if (bulkAiBusy) "AI..." else "✨ Bulk AI (${missingMeta.size})", color = palette.gold, fontSize = 11.sp, fontWeight = FontWeight.Bold) }
                    }
                    val failedItems = queueItems.filter { it.status == "failed" || it.status == "partial_failed" }
                    if (failedItems.isNotEmpty()) {
                        TextButton(onClick = {
                            scope.launch {
                                failedItems.forEach { fi -> ApiClient.fbPatch(settings, "${fi.queueNode}/${fi.id}", """{"status":"pending","retryCount":0}""") }
                                onNotify("🔄 Reset ${failedItems.size} failed item(s)")
                                onRefresh()
                            }
                        }) { Text("🔄 Retry (${failedItems.size})", color = palette.gold, fontSize = 11.sp, fontWeight = FontWeight.Bold) }
                    }
                }
            }
        }

        items(queueItems, key = { "${it.queueNode}_${it.id}" }) { q ->
            HubCard(palette = palette, modifier = Modifier.clickable { editingItem = q }) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (q.thumbUrl.isNotBlank()) {
                        AsyncImage(
                            model = q.thumbUrl,
                            contentDescription = q.fileName,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.size(56.dp).clip(RoundedCornerShape(10.dp)).background(palette.cardAlt)
                        )
                    } else {
                        Box(modifier = Modifier.size(56.dp).clip(RoundedCornerShape(10.dp)).background(palette.cardAlt), contentAlignment = Alignment.Center) {
                            Text(q.contentType.take(3), color = palette.gold, fontWeight = FontWeight.ExtraBold, fontSize = 12.sp)
                        }
                    }
                    Column(modifier = Modifier.weight(1f)) {
                        Text(q.title.ifBlank { q.fileName }, color = palette.text, fontWeight = FontWeight.Bold, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text("${q.fileFormat.ifBlank { q.contentType }} ${q.fileSize}".trim() + " · ${q.targets.joinToString(", ")}", color = palette.muted, fontSize = 11.sp, maxLines = 1)
                        Spacer(Modifier.height(3.dp))
                        SeoScorePill(q.title, q.keywords, palette)
                    }
                    Column(horizontalAlignment = Alignment.End) {
                        StatusPill(q.status, palette)
                        Row {
                            IconButton(modifier = Modifier.size(28.dp), onClick = { editingItem = q }) {
                                Icon(Icons.Rounded.Edit, contentDescription = "Edit", tint = palette.gold, modifier = Modifier.size(16.dp))
                            }
                            IconButton(modifier = Modifier.size(28.dp), onClick = {
                                scope.launch {
                                    ApiClient.fbPatch(settings, "${q.queueNode}/${q.id}", """{"pinned":${!q.pinned},"pinnedAt":${System.currentTimeMillis()}}""")
                                    onRefresh()
                                }
                            }) {
                                Icon(Icons.Rounded.PushPin, contentDescription = "Pin", tint = if (q.pinned) palette.gold else palette.muted, modifier = Modifier.size(16.dp))
                            }
                            IconButton(modifier = Modifier.size(28.dp), onClick = {
                                scope.launch {
                                    if (q.r2Key.isNotBlank()) ApiClient.deleteFromR2(settings, q.r2Key)
                                    ApiClient.fbDelete(settings, "${q.queueNode}/${q.id}")
                                    onNotify("🗑️ Deleted ${q.fileName}")
                                    onRefresh()
                                }
                            }) {
                                Icon(Icons.Rounded.Delete, contentDescription = "Delete", tint = palette.red, modifier = Modifier.size(16.dp))
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun EditQueueItemDialog(
    item: QueueItem,
    palette: HubPalette,
    settings: AppSettings,
    lockedSites: Set<String>,
    formatRules: Map<String, Boolean>,
    onDismiss: () -> Unit,
    onSaved: () -> Unit,
    onError: (String) -> Unit
) {
    val scope = rememberCoroutineScope()
    var title by remember(item.id) { mutableStateOf(item.title) }
    var kwText by remember(item.id) { mutableStateOf(item.keywords.joinToString(", ")) }
    var targets by remember(item.id) { mutableStateOf(item.targets.toSet()) }
    var saving by remember { mutableStateOf(false) }

    val allowed = remember(item.contentType, item.isAI, lockedSites, formatRules) {
        AppCatalog.getAllowedPlatforms(item.contentType, item.isAI, lockedSites, formatRules)
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = palette.card,
        titleContentColor = palette.text,
        textContentColor = palette.text,
        title = { Text("Edit ${item.fileName}", fontSize = 15.sp, fontWeight = FontWeight.ExtraBold, maxLines = 1, overflow = TextOverflow.Ellipsis) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                SeoScorePill(title, kwText.split(",").map { it.trim() }.filter { it.isNotEmpty() }, palette)
                OutlinedTextField(value = title, onValueChange = { title = it }, label = { Text("Title") }, singleLine = true)
                OutlinedTextField(value = kwText, onValueChange = { kwText = it }, label = { Text("Keywords") }, minLines = 3, maxLines = 5)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    AppCatalog.platforms.forEach { pl ->
                        val ok = pl.id in allowed
                        FilterChip(
                            selected = ok && pl.id in targets,
                            enabled = ok,
                            onClick = { targets = if (pl.id in targets) targets - pl.id else targets + pl.id },
                            label = { Text(pl.shortCode, fontSize = 10.sp) }
                        )
                    }
                }
                if (item.siteStatuses.isNotEmpty()) {
                    Text("Site Status:", fontWeight = FontWeight.Bold, fontSize = 11.sp, color = palette.muted)
                    item.siteStatuses.forEach { (site, st) ->
                        val err = item.siteErrors[site]
                        Text("• ${site.uppercase()}: $st${if (!err.isNullOrBlank()) " ($err)" else ""}", fontSize = 11.sp, color = if (st == "submitted") palette.green else palette.red)
                    }
                }
            }
        },
        confirmButton = {
            Button(
                enabled = !saving,
                onClick = {
                    scope.launch {
                        saving = true
                        val clean = AppCatalog.sanitizeKeywords(kwText.split(","))
                        val patch = JSONObject().apply {
                            put("title", title.trim())
                            put("description", title.trim())
                            put("keywords", JSONArray(clean))
                            put("targets", JSONArray(targets.toList()))
                        }.toString()
                        val ok = ApiClient.fbPatch(settings, "${item.queueNode}/${item.id}", patch)
                        saving = false
                        if (ok) onSaved() else onError("Failed to save item")
                    }
                },
                colors = ButtonDefaults.buttonColors(containerColor = palette.gold, contentColor = Color.Black)
            ) { Text(if (saving) "Saving..." else "Save", fontWeight = FontWeight.ExtraBold) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Cancel", color = palette.muted) }
        }
    )
}

@Composable
fun KpiMiniCard(label: String, value: String, palette: HubPalette, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(palette.card)
            .border(1.dp, palette.border, RoundedCornerShape(16.dp))
            .padding(12.dp)
    ) {
        Text(label, color = palette.muted, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(4.dp))
        Text(value, color = palette.text, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
    }
}
