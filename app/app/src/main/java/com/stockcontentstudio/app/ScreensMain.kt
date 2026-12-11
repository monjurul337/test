package com.stockcontentstudio.app

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.SurfaceTexture
import android.media.MediaMetadataRetriever
import android.media.MediaPlayer
import android.view.Surface
import android.view.TextureView
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.net.Uri
import android.provider.OpenableColumns
import android.widget.MediaController
import android.widget.VideoView
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import android.os.Build
import coil.ImageLoader
import coil.compose.AsyncImage
import android.graphics.Canvas
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import coil.decode.SvgDecoder
import coil.decode.VideoFrameDecoder
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import coil.request.ImageRequest
import coil.request.videoFrameMillis
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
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
    onOpenEarnings: () -> Unit,
    onToggleSchedule: () -> Unit = {}
) {
    val totalAvail = siteEarnings.sumOf { it.available }
    val pendingCnt = queueItems.count { it.status == "pending" || it.status == "partial_failed" }
    val submittedCnt = queueItems.count { it.status == "submitted" }
    val failedCnt = queueItems.count { it.status == "failed" }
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
                    .border(1.dp, Color(0x44FFC928), RoundedCornerShape(22.dp))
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
                        Text("$pendingCnt pending · $submittedCnt submitted · $failedCnt failed", color = Color(0xFFBDB49B), fontSize = 11.5.sp)
                        Spacer(Modifier.height(12.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            HubGoldButton("+ Upload", palette, onClick = onOpenUpload)
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(13.dp))
                                    .background(Color(0x22FFFFFF))
                                    .border(1.dp, Color(0x44FFC928), RoundedCornerShape(13.dp))
                                    .clickable { onOpenEarnings() }
                                    .padding(horizontal = 13.dp, vertical = 11.dp)
                            ) {
                                Text("Earnings", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 12.5.sp)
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
                        .background(if (scheduleEnabled) Color(0x2810B981) else Color(0x28F59E0B))
                        .border(1.dp, if (scheduleEnabled) Color(0x6610B981) else Color(0x66F59E0B), RoundedCornerShape(12.dp))
                        .clickable { onToggleSchedule() }
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = if (scheduleEnabled) "⏰ Auto: ON · in $countdown" else "⏸ Auto: OFF",
                        color = if (scheduleEnabled) Color(0xFF34D399) else Color(0xFFFBBF24),
                        fontSize = 11.sp, fontWeight = FontWeight.Bold
                    )
                    Text("$scheduleTime Dhaka · $dailyLimit/day", color = Color(0xFFE5DFCE), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }

        item {
            HubCard(palette = palette) {
                HubSectionHeader("💰 Stock Earnings", palette = palette, actionText = "Open Earnings ›", onAction = onOpenEarnings)
                siteEarnings.chunked(2).forEach { row ->
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        row.forEach { se ->
                            val pct = ((se.available / se.threshold) * 100.0).coerceIn(0.0, 100.0).toInt()
                            val pInfo = AppCatalog.platforms.firstOrNull { it.id == se.id }
                            Column(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(14.dp))
                                    .background(palette.cardAlt)
                                    .border(1.dp, palette.border, RoundedCornerShape(14.dp))
                                    .padding(10.dp)
                            ) {
                                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                        if (pInfo != null) PlatformBadgeIcon(pInfo, 18)
                                        Text(se.name, color = palette.text, fontSize = 11.5.sp, fontWeight = FontWeight.ExtraBold, maxLines = 1)
                                    }
                                    Text("$pct%", color = pInfo?.color ?: palette.gold, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold)
                                }
                                Spacer(Modifier.height(6.dp))
                                Text(String.format(Locale.US, "$%.2f", se.available), color = palette.text, fontSize = 19.sp, fontWeight = FontWeight.Black)
                                Spacer(Modifier.height(5.dp))
                                LinearProgressIndicator(
                                    progress = { (se.available / se.threshold).toFloat().coerceIn(0f, 1f) },
                                    modifier = Modifier.fillMaxWidth().height(5.dp).clip(RoundedCornerShape(3.dp)),
                                    color = pInfo?.color ?: palette.gold,
                                    trackColor = palette.border
                                )
                                Spacer(Modifier.height(4.dp))
                                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                    val agoTxt = if (pInfo?.harPending == true) "${se.downloads} sales" else "${se.downloads} sales · ${AppCatalog.formatTimeAgo(se.updatedAt)}"
                                    Text(agoTxt, color = palette.muted, fontSize = 10.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                                    Text(if (pInfo?.harPending == true) "HAR Pending" else "● Live", color = if (pInfo?.harPending == true) palette.muted else palette.green, fontSize = 9.5.sp, fontWeight = FontWeight.Bold)
                                }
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
                        .border(1.dp, palette.gold.copy(alpha = 0.3f), RoundedCornerShape(12.dp))
                        .clickable { onOpenEarnings() }
                        .padding(horizontal = 12.dp, vertical = 9.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column {
                        Text("All platforms available balance", color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        Text("View charts & breakdown ↗", color = palette.gold, fontSize = 10.5.sp, fontWeight = FontWeight.ExtraBold)
                    }
                    Text(String.format(Locale.US, "$%.2f", totalAvail), color = palette.gold, fontSize = 15.sp, fontWeight = FontWeight.Black)
                }
            }
        }

        item {
            val vecCnt = queueItems.count { it.contentType.equals("VECTOR", true) }
            val phoCnt = queueItems.count { it.contentType.equals("PHOTO", true) }
            val vidCnt = queueItems.count { it.contentType.equals("VIDEO", true) }
            val audCnt = queueItems.count { it.contentType.equals("AUDIO", true) }
            val psdCnt = queueItems.count { it.contentType.equals("PSD", true) || it.contentType.equals("TEMPLATE", true) }
            val statPairs = listOf(
                listOf("Queued" to "$pendingCnt", "Submitted" to "$submittedCnt"),
                listOf("Failed" to "$failedCnt", "Batch/Day" to "$dailyLimit"),
                listOf("Vectors" to "$vecCnt", "Photos" to "$phoCnt"),
                listOf("Videos" to "$vidCnt", "Audios" to "$audCnt"),
                listOf("PSD/Tpl" to "$psdCnt", "Total Files" to "${queueItems.size}")
            )
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                statPairs.forEach { pair ->
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        pair.forEach { (lbl, v) ->
                            Row(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(14.dp))
                                    .background(palette.card)
                                    .border(1.dp, palette.border, RoundedCornerShape(14.dp))
                                    .clickable { onOpenUpload() }
                                    .padding(horizontal = 12.dp, vertical = 10.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(lbl, color = palette.muted, fontSize = 11.5.sp, fontWeight = FontWeight.Bold)
                                Text(v, color = palette.text, fontSize = 15.sp, fontWeight = FontWeight.Black)
                            }
                        }
                    }
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("🕘 Recently Added in Queue", palette = palette, actionText = "Open queue ›", onAction = onOpenUpload)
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
                                AsyncImage(model = q.thumbUrl, contentDescription = q.fileName, contentScale = ContentScale.Fit, modifier = Modifier.size(42.dp).clip(RoundedCornerShape(9.dp)).background(palette.cardAlt))
                            }
                            Column(modifier = Modifier.weight(1f)) {
                                Text(q.title.ifBlank { q.fileName }, color = palette.text, fontSize = 13.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Text(q.contentType, color = palette.muted, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                            SeoScorePill(q.title, q.keywords, palette)
                            if (q.scheduledDate.isNotBlank() || q.pinned) {
                                Text("📌 ${q.scheduledDate.take(10).ifBlank { "PINNED" }}", color = palette.gold, fontSize = 10.sp, fontWeight = FontWeight.ExtraBold)
                            }
                        }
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
    bestSellers: List<SaleItem>,
    contentSplits: List<ContentSplit>,
    contentSplitsBySite: Map<String, List<ContentSplit>> = emptyMap(),
    portfolioTotals: Triple<Int, Int, Int>,
    portfolioBySite: Map<String, Triple<Int, Int, Int>> = emptyMap(),
    portfolioItems: List<PortfolioItem>,
    payouts: List<PayoutItem>,
    onSyncEarnings: (String) -> Unit = {}
) {
    var filterSite by remember { mutableStateOf("all") }
    var portfolioFilter by remember { mutableStateOf("all") }
    fun matchesSite(rawPlatform: String, site: String): Boolean {
        if (site == "all") return true
        val p = rawPlatform.lowercase().trim()
        return when (site) {
            "istock" -> p.contains("istock") || p.contains("getty") || p.contains("esp")
            "shutterstock" -> p.contains("shutter")
            else -> p.contains(site)
        }
    }
    val filteredSites = remember(siteEarnings, filterSite) { if (filterSite == "all") siteEarnings else siteEarnings.filter { it.id == filterSite } }
    val filteredSales = remember(recentSales, filterSite) { recentSales.filter { matchesSite(it.platform, filterSite) } }
    val filteredPayouts = remember(payouts, filterSite) { payouts.filter { matchesSite(it.platform, filterSite) } }
    val filteredPortfolioItems = remember(portfolioItems, filterSite) { portfolioItems.filter { matchesSite(it.platform, filterSite) } }
    val filteredPortfolioTotals = remember(portfolioTotals, portfolioBySite, filteredPortfolioItems, filterSite) {
        if (filterSite == "all") portfolioTotals
        else portfolioBySite[filterSite] ?: Triple(
            filteredPortfolioItems.count { it.status == "approved" },
            filteredPortfolioItems.count { it.status == "pending" },
            filteredPortfolioItems.count { it.status == "rejected" }
        )
    }
    val filteredContentSplits = remember(contentSplits, contentSplitsBySite, filterSite) {
        if (filterSite == "all") contentSplits else (contentSplitsBySite[filterSite] ?: emptyList())
    }
    val filteredBestSellers = remember(bestSellers, filteredSales, filterSite) {
        if (filterSite == "all") bestSellers
        else {
            val map = linkedMapOf<String, SaleItem>()
            filteredSales.forEach { s ->
                val k = s.title.trim().lowercase()
                val cur = map[k]
                map[k] = if (cur == null) s else cur.copy(amount = cur.amount + s.amount, count = cur.count + s.count)
            }
            map.values.sortedByDescending { it.amount }.take(8)
        }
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
                HubPill("All Platforms", filterSite == "all", palette, onClick = { filterSite = "all" })
                siteEarnings.forEach { se ->
                    val pCol = AppCatalog.platforms.firstOrNull { it.id == se.id }?.color ?: palette.gold
                    HubPill(se.name, filterSite == se.id, palette, dotColor = pCol, onClick = { filterSite = se.id })
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("⚡ 1-Click Browser Live Earnings Sync", badge = "6 Marketplaces", palette = palette)
                HubGoldButton("💰 Sync Live Earnings Now", palette, greenStyle = true, modifier = Modifier.fillMaxWidth()) {
                    onSyncEarnings(filterSite)
                }
            }
        }
        item {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                KpiMiniCard("PAYABLE BALANCE", String.format(Locale.US, "$%.2f", totalAvail), Icons.Rounded.AttachMoney, palette, Modifier.weight(1f))
                KpiMiniCard("THIS MONTH", String.format(Locale.US, "$%.2f", totalMonth), Icons.Rounded.TrendingUp, palette, Modifier.weight(1f))
            }
        }
        item {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                KpiMiniCard("TOTAL REVENUE", String.format(Locale.US, "$%.2f", totalAll), Icons.Rounded.BarChart, palette, Modifier.weight(1f))
                KpiMiniCard("DOWNLOADS", "$totalDl", Icons.Rounded.Download, palette, Modifier.weight(1f))
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("📊 Daily Overview", badge = "Stacked", palette = palette)
                DailyStackedBarChart(dailyPoints, palette, filterSite = filterSite)
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("🏦 Payout Threshold Progress", badge = "Min Cashout", palette = palette)
                filteredSites.forEach { se ->
                    val frac = (se.available / se.threshold).toFloat().coerceIn(0f, 1f)
                    val pInfo = AppCatalog.platforms.firstOrNull { it.id == se.id }
                    Column(modifier = Modifier.padding(vertical = 6.dp)) {
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                                if (pInfo != null) PlatformBadgeIcon(pInfo, 20)
                                Text(se.name, color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 13.sp)
                            }
                            Text(String.format(Locale.US, "$%.2f / $%.0f (%d%%)", se.available, se.threshold, (frac * 100).toInt()), color = palette.muted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        }
                        Spacer(Modifier.height(5.dp))
                        LinearProgressIndicator(
                            progress = { frac },
                            modifier = Modifier.fillMaxWidth().height(7.dp).clip(RoundedCornerShape(4.dp)),
                            color = pInfo?.color ?: palette.gold,
                            trackColor = palette.border
                        )
                    }
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("🌐 Split by Platform", badge = "Revenue Share", palette = palette)
                val grand = filteredSites.sumOf { maxOf(it.total, it.available) }.coerceAtLeast(0.01)
                filteredSites.forEach { se ->
                    val eff = maxOf(se.total, se.available)
                    val pct = ((eff / grand) * 100.0).toInt()
                    val pInfo = AppCatalog.platforms.firstOrNull { it.id == se.id }
                    Row(modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                            if (pInfo != null) PlatformBadgeIcon(pInfo, 18)
                            Text(se.name, color = palette.text, fontSize = 12.5.sp, fontWeight = FontWeight.Bold)
                        }
                        Text(String.format(Locale.US, "$%.2f (%d%%)", eff, pct), color = palette.muted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    }
                }
            }
        }
        if (filteredContentSplits.isNotEmpty()) {
            item {
                HubCard(palette = palette) {
                    HubSectionHeader("🎨 Split by Content Type", badge = "By Format", palette = palette)
                    val totCt = filteredContentSplits.sumOf { it.amount }.coerceAtLeast(0.01)
                    filteredContentSplits.forEach { cs ->
                        val frac = (cs.amount / totCt).toFloat().coerceIn(0f, 1f)
                        Column(modifier = Modifier.padding(vertical = 4.dp)) {
                            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                Text(cs.type, color = palette.text, fontWeight = FontWeight.Bold, fontSize = 12.sp)
                                Text(String.format(Locale.US, "$%.2f · %d dl", cs.amount, cs.downloads), color = palette.muted, fontSize = 11.5.sp)
                            }
                            Spacer(Modifier.height(3.dp))
                            LinearProgressIndicator(progress = { frac }, modifier = Modifier.fillMaxWidth().height(5.dp).clip(RoundedCornerShape(3.dp)), color = palette.gold, trackColor = palette.border)
                        }
                    }
                }
            }
        }
        if (dailyPoints.isNotEmpty()) {
            item {
                HubCard(palette = palette) {
                    HubSectionHeader("📅 Day by Day", badge = "Last 7d", palette = palette)
                    dailyPoints.takeLast(7).reversed().forEach { pt ->
                        Row(modifier = Modifier.fillMaxWidth().padding(vertical = 3.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                            Text(pt.label.ifBlank { pt.date }, color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                            val dayAmt = when (filterSite) {
                                "adobe" -> pt.adobe
                                "shutterstock" -> pt.shutterstock
                                "pond5" -> pt.pond5
                                "freepik" -> pt.freepik
                                "vecteezy" -> pt.vecteezy
                                "istock" -> pt.istock
                                else -> pt.total()
                            }
                            Text(String.format(Locale.US, "$%.2f", dayAmt), color = palette.gold, fontSize = 12.5.sp, fontWeight = FontWeight.ExtraBold)
                        }
                    }
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("🧾 Payments History", badge = "${filteredPayouts.size} payouts", palette = palette)
                if (filteredPayouts.isEmpty()) {
                    Text("No payout history synced for this platform yet.", color = palette.muted, fontSize = 12.sp)
                } else {
                    filteredPayouts.take(10).forEach { py ->
                        Row(modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("${py.platform} · ${py.method}".trim(' ', '·'), color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                                Text("${py.date} · ${py.status}", color = palette.muted, fontSize = 11.sp)
                            }
                            Text(String.format(Locale.US, "$%.2f", py.amount), color = palette.green, fontWeight = FontWeight.Black, fontSize = 13.sp)
                        }
                    }
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("📂 Live Portfolio Status", badge = "✅${filteredPortfolioTotals.first} ⏳${filteredPortfolioTotals.second} ❌${filteredPortfolioTotals.third}", palette = palette)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("all" to "All", "approved" to "✅ Approved", "pending" to "⏳ Pending", "rejected" to "❌ Rejected").forEach { (id, lbl) ->
                        HubPill(lbl, portfolioFilter == id, palette) { portfolioFilter = id }
                    }
                }
                Spacer(Modifier.height(8.dp))
                val visPort = filteredPortfolioItems.filter { portfolioFilter == "all" || it.status == portfolioFilter }
                if (visPort.isEmpty()) {
                    Text("No portfolio items in this filter.", color = palette.muted, fontSize = 12.sp)
                } else {
                    visPort.take(15).forEach { pi ->
                        Column(modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
                            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                Text(pi.title, color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                                StatusPill(pi.status, palette)
                            }
                            Text("${pi.platform} · ${pi.mediaType}${if (pi.reason.isNotBlank()) " · ${pi.reason}" else ""}", color = palette.muted, fontSize = 10.5.sp, maxLines = 2)
                        }
                    }
                }
            }
        }
        if (filteredBestSellers.isNotEmpty()) {
            item {
                HubCard(palette = palette) {
                    HubSectionHeader("🏆 Best Sellers & Top Niches", badge = "Top ${filteredBestSellers.size}", palette = palette)
                    filteredBestSellers.forEach { b ->
                        Row(modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(b.title, color = palette.text, fontSize = 12.5.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text("${b.platform} · ×${b.count} sales", color = palette.muted, fontSize = 11.sp)
                            }
                            Text(String.format(Locale.US, "$%.2f", b.amount), color = palette.gold, fontWeight = FontWeight.Black, fontSize = 13.sp)
                        }
                    }
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("💵 Recent Sales", badge = "${filteredSales.size} items", palette = palette)
                if (filteredSales.isEmpty()) {
                    Text("No sales synced yet. Tap Sync Live Earnings in Control.", color = palette.muted, fontSize = 12.sp)
                } else {
                    filteredSales.take(20).forEach { s ->
                        Row(modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(s.title, color = palette.text, fontSize = 12.5.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text("${s.platform} · ${s.date}${if (s.count > 1) " · ×${s.count}" else ""}", color = palette.muted, fontSize = 11.sp)
                            }
                            Text(String.format(Locale.US, "+$%.2f", s.amount), color = palette.green, fontWeight = FontWeight.Black, fontSize = 13.sp)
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
    focusItemId: String? = null,
    onConsumeFocusItem: () -> Unit = {},
    onRefresh: () -> Unit,
    onNotify: (String) -> Unit,
    onSaveGeminiKeys: (String) -> Unit = {}
) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val listState = rememberLazyListState()
    var highlightedId by remember { mutableStateOf<String?>(null) }

    var pickedUris by remember { mutableStateOf<List<Uri>>(emptyList()) }
    var contentType by remember { mutableStateOf("VECTOR") }
    var isAi by remember { mutableStateOf(false) }
    LaunchedEffect(settings.firebaseUrl) {
        runCatching {
            val raw = ApiClient.fbGet(settings, "dashboardSettings/sftpIsAI")?.trim()?.lowercase()
            if (raw == "true" || raw == "\"true\"") isAi = true
            else if (raw == "false" || raw == "\"false\"") isAi = false
        }
    }
    var isEditorial by remember { mutableStateOf(false) }
    var includesAudio by remember { mutableStateOf(false) }
    var seamlessLoop by remember { mutableStateOf(false) }
    var autoConvertVector by remember { mutableStateOf(true) }
    var title by remember { mutableStateOf("") }
    var description by remember { mutableStateOf("") }
    var keywordsText by remember { mutableStateOf("") }
    var showKeyPool by remember { mutableStateOf(false) }
    var keyPoolText by remember(settings.geminiApiKey) { mutableStateOf(settings.geminiApiKey) }
    var uploading by remember { mutableStateOf(false) }
    var uploadTitleTxt by remember { mutableStateOf("File Upload Processing...") }
    var uploadFileTxt by remember { mutableStateOf("") }
    var uploadStageTxt by remember { mutableStateOf("Uploading to R2...") }
    var uploadProgFrac by remember { mutableStateOf(0.15f) }
    var aiBusy by remember { mutableStateOf(false) }
    var batchPerFileAi by remember { mutableStateOf(true) }
    var bulkAiBusy by remember { mutableStateOf(false) }
    var editingItem by remember { mutableStateOf<QueueItem?>(null) }
    var pinningItem by remember { mutableStateOf<QueueItem?>(null) }
    var previewingItem by remember { mutableStateOf<QueueItem?>(null) }
    var statusFilter by remember { mutableStateOf("all") }
    var searchQuery by remember { mutableStateOf("") }
    var confirmDeleteAll by remember { mutableStateOf(false) }

    val allowed = remember(contentType, isAi, lockedSites, formatRules) {
        AppCatalog.getAllowedPlatforms(contentType, isAi, lockedSites, formatRules)
    }
    var selectedTargets by remember(allowed) { mutableStateOf(allowed) }

    fun uploadUrisDirectly(uris: List<Uri>, ct: String, targets: Set<String>) {
        if (uris.isEmpty() || targets.isEmpty()) return
        scope.launch {
            uploading = true
            var done = 0
            val ctInfo = AppCatalog.contentTypes.firstOrNull { it.id == ct } ?: AppCatalog.contentTypes.first()
            val cleanKws = AppCatalog.sanitizeKeywords(keywordsText.split(",").map { it.trim() }.filter { it.isNotEmpty() })
            val parallelFiles = if (uris.size > 1) 3 else 1
            uploadTitleTxt = if (uris.size > 1) "⚡ Bulk Uploading ${uris.size} Files (3x parallel)" else "Uploading File 1 of 1"
            for (batch in uris.withIndex().chunked(parallelFiles)) {
                uploadFileTxt = batch.joinToString(", ") { queryDisplayName(ctx, it.value) }.take(60)
                uploadStageTxt = "⚡ Uploading ${done + 1}..${minOf(done + batch.size, uris.size)} of ${uris.size}..."
                uploadProgFrac = ((done + 0.35f) / uris.size.toFloat()).coerceIn(0.1f, 0.92f)
                val batchRes = coroutineScope {
                    batch.map { (idx, u) ->
                        async(Dispatchers.IO) {
                            runCatching {
                                val fname = queryDisplayName(ctx, u)
                                val mime = ctx.contentResolver.getType(u) ?: "application/octet-stream"
                                val (r2Key, fileUrl, uploadedLen) = ApiClient.uploadUriToR2(ctx, settings, u, fname, mime)
                                val itemTitle = if (uris.size == 1 && title.isNotBlank()) title.trim() else fname.substringBeforeLast('.').replace(Regex("[_-]+"), " ")
                                val itemDesc = if (uris.size == 1 && description.isNotBlank()) description.trim() else itemTitle
                                val payload = JSONObject().apply {
                                    put("fileName", fname); put("fileUrl", fileUrl); put("r2Key", r2Key)
                                    put("title", itemTitle); put("description", itemDesc); put("keywords", JSONArray(cleanKws))
                                    put("contentType", ct); put("fileSize", AppCatalog.formatBytes(uploadedLen))
                                    put("fileFormat", fname.substringAfterLast('.', "").uppercase())
                                    put("isAI", isAi); put("isEditorial", isEditorial); put("includesAudio", includesAudio); put("seamlessLoop", seamlessLoop); put("autoConvertVector", autoConvertVector)
                                    put("targets", JSONArray(targets.toList())); put("status", "pending"); put("createdAt", System.currentTimeMillis() + idx)
                                }
                                ApiClient.fbPost(settings, ctInfo.queueNode, payload.toString())
                            }
                        }
                    }.awaitAll()
                }
                batchRes.forEach { r ->
                    if (r.isSuccess) done++ else onNotify("Upload error: ${r.exceptionOrNull()?.message}")
                }
                uploadProgFrac = (done.toFloat() / uris.size.toFloat()).coerceIn(0.15f, 0.99f)
            }
            uploading = false; pickedUris = emptyList(); title = ""; description = ""; keywordsText = ""
            onNotify("✅ Queued $done file(s) directly!"); onRefresh()
        }
    }

    val filePicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNotEmpty()) {
            pickedUris = uris
            val firstName = queryDisplayName(ctx, uris.first())
            val detectedCt = AppCatalog.detectContentType(firstName)
            contentType = detectedCt
            val autoTargets = AppCatalog.getAllowedPlatforms(detectedCt, isAi, lockedSites, formatRules)
            selectedTargets = autoTargets
            if (title.isBlank()) title = firstName.substringBeforeLast('.').replace(Regex("[_-]+"), " ")
            onNotify("⏫ Uploading ${uris.size} file(s) directly to R2 & Queue...")
            uploadUrisDirectly(uris, detectedCt, autoTargets)
        }
    }

    val isAcc2Sftp = settings.firebaseUrl.contains("adobe2", ignoreCase = true)
    var sftpSelectedSites by remember(settings.firebaseUrl) {
        mutableStateOf(
            if (isAcc2Sftp) setOf("adobe")
            else setOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy", "istock")
        )
    }
    var sftpUploading by remember { mutableStateOf(false) }
    var sftpPinDate by remember { mutableStateOf("") }
    var sftpPickedUris by remember { mutableStateOf<List<Pair<Uri, String>>>(emptyList()) }

    val sftpFilePicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNotEmpty()) {
            val mapped = uris.map { u -> u to queryDisplayName(ctx, u) }
            sftpPickedUris = mapped
            onNotify("📂 Selected ${mapped.size} file(s) for SFTP")
        }
    }

    fun getSftpMatrixBlocked(): Map<String, String> {
        val blocked = mutableMapOf<String, String>()
        val allIds = listOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy", "istock")
        AppCatalog.pausedPlatforms.forEach { blocked[it] = "Paused" }
        lockedSites.forEach { if (it !in blocked) blocked[it] = "Locked" }
        if (isAi) {
            listOf("shutterstock", "pond5", "istock").forEach { if (it !in blocked) blocked[it] = "AI ON blocked" }
        }
        if (sftpPickedUris.isNotEmpty()) {
            // Smart Union: keep a site enabled if AT LEAST ONE picked file supports it;
            // runSftpUploadBatch() auto-skips unsupported sites per file.
            val supportedByAny = mutableSetOf<String>()
            val firstReason = mutableMapOf<String, String>()
            sftpPickedUris.forEach { (_, fname) ->
                val ct = AppCatalog.detectContentType(fname)
                val allowedForCt = AppCatalog.getAllowedPlatforms(ct, isAi, lockedSites, formatRules)
                allIds.forEach { s ->
                    if (s in allowedForCt) supportedByAny.add(s)
                    else if (s !in firstReason) firstReason[s] = "$ct unsupported"
                }
            }
            allIds.forEach { s ->
                if (s !in supportedByAny && s !in blocked && s in firstReason) {
                    blocked[s] = firstReason[s] ?: "Unsupported"
                }
            }
        }
        return blocked
    }

    fun runSftpUploadBatch(saveForSchedule: Boolean) {
        if (sftpPickedUris.isEmpty()) {
            onNotify("📂 Tap 'Choose SFTP Files' first.")
            return
        }
        val blockedNow = getSftpMatrixBlocked()
        val activeTargets = (if (isAcc2Sftp) listOf("adobe") else sftpSelectedSites.toList())
            .filter { it !in blockedNow }
        if (activeTargets.isEmpty()) {
            onNotify("Select at least 1 supported SFTP target site.")
            return
        }
        val batch = sftpPickedUris
        val pinIso = sftpPinDate.trim()
        scope.launch {
            sftpUploading = true
            var pushed = 0
            for ((idx, pair) in batch.withIndex()) {
                val (u, fname) = pair
                runCatching {
                    val mime = ctx.contentResolver.getType(u) ?: "application/octet-stream"
                    val (r2Key, fileUrl, uploadedLen) = ApiClient.uploadUriToR2(ctx, settings, u, fname, mime)
                    val ct = AppCatalog.detectContentType(fname)
                    val allowedForCt = AppCatalog.getAllowedPlatforms(ct, isAi, lockedSites, formatRules)
                    val matrixTargets = activeTargets.filter { it in allowedForCt }
                    val skippedForFile = activeTargets.filter { it !in allowedForCt }
                    if (matrixTargets.isEmpty()) {
                        onNotify("⏭️ Skipped $fname ($ct) — no supported target site.")
                        return@runCatching
                    }
                    val jobId = "sftp_${System.currentTimeMillis()}_${idx}_${(1000..9999).random()}"
                    val payload = JSONObject().apply {
                        put("status", "pending")
                        put("uploadMode", "sftp")
                        put("scheduleOnly", saveForSchedule)
                        put("scheduledDate", if (saveForSchedule && pinIso.isNotBlank()) "${pinIso}T10:00:00+06:00" else "")
                        put("pinned", saveForSchedule && pinIso.isNotBlank())
                        if (saveForSchedule && pinIso.isNotBlank()) put("pinnedAt", System.currentTimeMillis())
                        put("isAI", isAi)
                        put("fileName", fname)
                        put("title", fname.substringBeforeLast('.').replace(Regex("[_-]+"), " "))
                        put("contentType", ct)
                        put("fileSize", AppCatalog.formatBytes(uploadedLen))
                        put("fileFormat", fname.substringAfterLast('.', "").uppercase())
                        put("r2Key", r2Key)
                        put("fileUrl", fileUrl)
                        put("targets", JSONArray(matrixTargets))
                        put("skippedSites", JSONArray(skippedForFile))
                        put("createdAt", System.currentTimeMillis() + idx)
                    }
                    ApiClient.fbPut(settings, "sftpQueue/$jobId", payload.toString())
                    pushed++
                }.onFailure { onNotify("SFTP upload err: ${it.message}") }
            }
            if (pushed > 0) {
                sftpPickedUris = emptyList()
                if (saveForSchedule) {
                    onNotify(if (pinIso.isNotBlank()) "📅 Saved $pushed file(s) to Schedule ($pinIso)!" else "📅 Saved $pushed file(s) to Schedule Queue!")
                    sftpPinDate = ""
                } else {
                    val wf = if (isAcc2Sftp) "main-acc2.yml" else "main.yml"
                    runCatching { ApiClient.triggerGhWorkflow(settings, wf, mapOf("run_mode" to "sftp_push")) }
                    onNotify("📡 Sent $pushed file(s) to SFTP Push & Queue!")
                }
                onRefresh()
            }
            sftpUploading = false
        }
    }

    val zipPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            scope.launch {
                uploading = true
                uploadTitleTxt = "Processing Archive (.zip)"
                uploadFileTxt = queryDisplayName(ctx, uri)
                uploadStageTxt = "Extracting & uploading to R2..."
                uploadProgFrac = 0.25f
                runCatching {
                    val bytes = ctx.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: throw RuntimeException("Cannot read ZIP")
                    val pairs = AppCatalog.unpackSmartArchive(bytes)
                    if (pairs.isEmpty()) throw RuntimeException("No valid stock files inside ZIP")
                    var queued = 0
                    for (batch in pairs.withIndex().chunked(3)) {
                        uploadStageTxt = "⚡ Bulk uploading ${queued + 1}..${minOf(queued + batch.size, pairs.size)} of ${pairs.size}..."
                        uploadProgFrac = ((queued + 0.4f) / pairs.size.toFloat()).coerceIn(0.2f, 0.95f)
                        val resList = coroutineScope {
                            batch.map { (pIdx, pair) ->
                                async(Dispatchers.IO) {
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
                                        put("fileName", pair.mainName); put("fileUrl", fileUrl); put("r2Key", r2Key)
                                        if (previewUrl.isNotBlank()) put("previewUrl", previewUrl)
                                        put("title", itemTitle); put("description", itemTitle); put("keywords", JSONArray())
                                        put("contentType", pair.contentType); put("fileSize", AppCatalog.formatBytes(pair.mainBytes.size.toLong()))
                                        put("fileFormat", pair.mainName.substringAfterLast('.', "").uppercase())
                                        put("isAI", isAi); put("isEditorial", isEditorial); put("includesAudio", includesAudio); put("seamlessLoop", seamlessLoop); put("autoConvertVector", autoConvertVector)
                                        put("targets", JSONArray(tList)); put("status", "pending"); put("createdAt", System.currentTimeMillis() + pIdx)
                                    }
                                    ApiClient.fbPost(settings, ctInfo.queueNode, payload.toString())
                                    true
                                }
                            }.awaitAll()
                        }
                        queued += resList.size
                        uploadProgFrac = (queued.toFloat() / pairs.size.toFloat()).coerceIn(0.25f, 0.99f)
                    }
                    onNotify("📦 Smart Archive imported $queued asset(s)!")
                    onRefresh()
                }.onFailure { onNotify("Archive import error: ${it.message}") }
                uploading = false
            }
        }
    }

    val kwList = remember(keywordsText) { keywordsText.split(",").map { it.trim() }.filter { it.isNotEmpty() } }

    if (confirmDeleteAll) {
        AlertDialog(
            onDismissRequest = { confirmDeleteAll = false },
            containerColor = palette.card,
            title = { Text("Delete all ${queueItems.size} queue items?", color = palette.text, fontWeight = FontWeight.ExtraBold) },
            text = { Text("This removes all queued items from Firebase and Cloudflare R2.", color = palette.muted) },
            confirmButton = {
                HubSecondaryButton("Delete All", palette, danger = true) {
                    confirmDeleteAll = false
                    scope.launch {
                        queueItems.forEach { qi ->
                            if (qi.r2Key.isNotBlank()) ApiClient.deleteFromR2(settings, qi.r2Key)
                            ApiClient.fbDelete(settings, "${qi.queueNode}/${qi.id}")
                        }
                        onNotify("🗑️ Cleared all queue items")
                        onRefresh()
                    }
                }
            },
            dismissButton = { HubSecondaryButton("Cancel", palette) { confirmDeleteAll = false } }
        )
    }

    pinningItem?.let { pItem ->
        val tz = remember { TimeZone.getTimeZone("Asia/Dhaka") }
        val isoFmt = remember { java.text.SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { timeZone = tz } }
        val lblFmt = remember { java.text.SimpleDateFormat("EEE · MMM d", Locale.US).apply { timeZone = tz } }
        fun applyPin(pin: Boolean, dateIso: String) {
            pinningItem = null
            scope.launch {
                val body = JSONObject().apply {
                    put("pinned", pin)
                    put("scheduledDate", if (pin) dateIso else "")
                    if (pin) put("pinnedAt", System.currentTimeMillis()) else put("pinnedAt", JSONObject.NULL)
                }.toString()
                ApiClient.fbPatch(settings, "${pItem.queueNode}/${pItem.id}", body)
                onNotify(if (pin) "📌 Pinned ${pItem.fileName} for $dateIso" else "Unpinned ${pItem.fileName}")
                onRefresh()
            }
        }
        AlertDialog(
            onDismissRequest = { pinningItem = null },
            containerColor = palette.card,
            title = { Text("📌 Pin to Upload Date", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 16.sp) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    for (dOff in 0..5) {
                        val c = Calendar.getInstance(tz).apply { add(Calendar.DAY_OF_MONTH, dOff) }
                        val iso = isoFmt.format(c.time)
                        val lbl = when (dOff) {
                            0 -> "Today ($iso)"
                            1 -> "Tomorrow ($iso)"
                            else -> "${lblFmt.format(c.time)} ($iso)"
                        }
                        HubSecondaryButton("📌 $lbl", palette, modifier = Modifier.fillMaxWidth()) {
                            applyPin(true, iso)
                        }
                    }
                    HubGoldButton("📅 Pick Custom Date", palette, modifier = Modifier.fillMaxWidth()) {
                        val init = Calendar.getInstance(tz)
                        android.app.DatePickerDialog(
                            ctx,
                            { _, y, moIdx, dy ->
                                val picked = String.format(Locale.US, "%04d-%02d-%02d", y, moIdx + 1, dy)
                                applyPin(true, picked)
                            },
                            init.get(Calendar.YEAR),
                            init.get(Calendar.MONTH),
                            init.get(Calendar.DAY_OF_MONTH)
                        ).show()
                    }
                    if (pItem.pinned || pItem.scheduledDate.isNotBlank()) {
                        HubSecondaryButton("Unpin Item", palette, danger = true, modifier = Modifier.fillMaxWidth()) {
                            applyPin(false, "")
                        }
                    }
                }
            },
            confirmButton = {},
            dismissButton = { HubSecondaryButton("Cancel", palette) { pinningItem = null } }
        )
    }

    if (uploading) {
        androidx.compose.ui.window.Dialog(onDismissRequest = {}) {
            HubCard(palette = palette) {
                Column(
                    modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    CircularProgressIndicator(color = palette.gold, strokeWidth = 3.5.dp, modifier = Modifier.size(44.dp))
                    Text(uploadTitleTxt, color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 16.sp)
                    if (uploadFileTxt.isNotBlank()) {
                        Text(uploadFileTxt, color = palette.muted, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    LinearProgressIndicator(
                        progress = { uploadProgFrac },
                        modifier = Modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(6.dp)),
                        color = palette.gold,
                        trackColor = palette.border
                    )
                    Text(uploadStageTxt, color = palette.gold, fontWeight = FontWeight.Bold, fontSize = 12.sp)
                }
            }
        }
    }

    previewingItem?.let { pItem ->
        MediaPreviewDialog(
            item = pItem,
            palette = palette,
            onDismiss = { previewingItem = null }
        )
    }

    editingItem?.let { item ->
        EditQueueItemDialog(
            item = item, palette = palette, settings = settings, lockedSites = lockedSites, formatRules = formatRules,
            onDismiss = { editingItem = null },
            onSaved = { editingItem = null; onNotify("✅ Updated ${item.fileName}"); onRefresh() },
            onError = { onNotify(it) }
        )
    }

    LaunchedEffect(focusItemId, queueItems) {
        if (!focusItemId.isNullOrBlank()) {
            statusFilter = "all"
            searchQuery = ""
            val idx = queueItems.indexOfFirst { it.id == focusItemId }
            if (idx >= 0) {
                highlightedId = focusItemId
                val target = queueItems[idx]
                onNotify("🔍 Showing: ${target.title.ifBlank { target.fileName }}")
                kotlinx.coroutines.delay(80)
                listState.animateScrollToItem(4 + idx)
                onConsumeFocusItem()
                kotlinx.coroutines.delay(3500)
                if (highlightedId == focusItemId) highlightedId = null
            } else {
                onConsumeFocusItem()
            }
        }
    }

    LazyColumn(
        state = listState,
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            HubCard(palette = palette) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("📡 Upload to SFTP & Schedule", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                        Text(if (isAcc2Sftp) "ADOBE STOCK SFTP · PUSH NOW OR SCHEDULE" else "ALL 6 SITES · PUSH NOW OR SCHEDULE", color = palette.gold, fontSize = 10.sp, fontWeight = FontWeight.ExtraBold)
                    }
                }
                Spacer(Modifier.height(10.dp))
                HubSecondaryButton(
                    if (sftpPickedUris.isEmpty()) "📂 Choose SFTP Files" else "📂 Choose SFTP Files (${sftpPickedUris.size} selected)",
                    palette,
                    enabled = !sftpUploading && !uploading,
                    modifier = Modifier.fillMaxWidth()
                ) {
                    sftpFilePicker.launch(arrayOf("*/*"))
                }
                if (sftpPickedUris.isNotEmpty()) {
                    Spacer(Modifier.height(8.dp))
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        val previewTargets = if (isAcc2Sftp) listOf("adobe") else sftpSelectedSites.toList()
                        sftpPickedUris.forEach { (_, fname) ->
                            val ct = AppCatalog.detectContentType(fname)
                            val allowedForCt = AppCatalog.getAllowedPlatforms(ct, isAi, lockedSites, formatRules)
                            val goSites = previewTargets.filter { it in allowedForCt }
                            val skipSites = previewTargets.filter { it !in allowedForCt && it !in AppCatalog.pausedPlatforms }
                            val routeTxt = if (goSites.isNotEmpty()) goSites.joinToString(", ") else "None"
                            val skipTxt = if (skipSites.isNotEmpty()) " · Skip: ${skipSites.joinToString(", ")}" else ""
                            Text(
                                "$ct · $fname → $routeTxt$skipTxt",
                                color = palette.text,
                                fontSize = 10.5.sp,
                                fontWeight = FontWeight.SemiBold,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(if (goSites.isNotEmpty()) palette.goldSoft else palette.cardAlt)
                                    .border(1.dp, if (goSites.isNotEmpty()) palette.gold else palette.red, RoundedCornerShape(12.dp))
                                    .padding(horizontal = 10.dp, vertical = 5.dp)
                            )
                        }
                        Text(
                            "✕ Clear",
                            color = palette.red,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.ExtraBold,
                            modifier = Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(palette.cardAlt)
                                .border(1.dp, palette.border, RoundedCornerShape(999.dp))
                                .clickable { sftpPickedUris = emptyList() }
                                .padding(horizontal = 10.dp, vertical = 4.dp)
                        )
                    }
                }
                Spacer(Modifier.height(10.dp))
                val sftpBlockedMap = getSftpMatrixBlocked()
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    val sftpPlatforms = if (isAcc2Sftp) AppCatalog.platforms.filter { it.id == "adobe" } else AppCatalog.platforms
                    sftpPlatforms.forEach { p ->
                        val isLocked = p.id in sftpBlockedMap
                        val active = (p.id in sftpSelectedSites) && !isLocked
                        Row(
                            modifier = Modifier
                                .alpha(if (isLocked) 0.42f else 1f)
                                .clip(RoundedCornerShape(999.dp))
                                .background(if (active) palette.goldSoft else palette.cardAlt)
                                .border(1.dp, if (active) palette.gold else palette.border, RoundedCornerShape(999.dp))
                                .clickable(enabled = !isLocked) {
                                    sftpSelectedSites = if (active) sftpSelectedSites - p.id else sftpSelectedSites + p.id
                                }
                                .padding(horizontal = 10.dp, vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            PlatformBadgeIcon(p, 18)
                            Text(
                                p.name,
                                color = if (active) palette.text else palette.muted,
                                fontSize = 11.5.sp,
                                fontWeight = if (active) FontWeight.ExtraBold else FontWeight.SemiBold
                            )
                            if (isLocked) {
                                Text("🔒", fontSize = 10.sp)
                            } else if (active) {
                                Text("✓", color = palette.gold, fontSize = 11.sp, fontWeight = FontWeight.Black)
                            }
                        }
                    }
                }
                if (sftpBlockedMap.isNotEmpty()) {
                    Spacer(Modifier.height(6.dp))
                    Text(
                        "🛡️ Matrix Guard: locked " + sftpBlockedMap.entries.joinToString(", ") { "${it.key} (${it.value})" },
                        color = palette.muted,
                        fontSize = 10.5.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubPill(if (isAi) "✓ AI Generated" else "AI Generated", isAi, palette, accent = Color(0xFFEC4899)) {
                        val nextAi = !isAi
                        isAi = nextAi
                        scope.launch {
                            runCatching { ApiClient.fbPatch(settings, "dashboardSettings", """{"sftpIsAI":$nextAi}""") }
                        }
                    }
                    HubPill(if (showKeyPool) "🔑 Hide Gemini Keys" else "🔑 Gemini Keys", showKeyPool, palette) {
                        showKeyPool = !showKeyPool
                    }
                }
                if (showKeyPool) {
                    Spacer(Modifier.height(8.dp))
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(palette.cardAlt)
                            .border(1.dp, palette.border, RoundedCornerShape(14.dp))
                            .padding(12.dp)
                    ) {
                        HubInput(
                            keyPoolText,
                            { keyPoolText = it },
                            "Gemini Multi-Key Pool (one per line or comma-separated)",
                            palette,
                            placeholder = "AIzaSy..., AIzaSy...",
                            minLines = 3,
                            maxLines = 5
                        )
                        Spacer(Modifier.height(8.dp))
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            HubGoldButton("💾 Save All Keys", palette, modifier = Modifier.weight(1f)) {
                                onSaveGeminiKeys(keyPoolText.trim())
                            }
                            HubSecondaryButton("🧪 Test All Keys", palette, modifier = Modifier.weight(1f)) {
                                scope.launch {
                                    onNotify(ApiClient.testGeminiKey(settings.copy(geminiApiKey = keyPoolText.trim())))
                                }
                            }
                        }
                    }
                }
                Spacer(Modifier.height(10.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubGoldButton(
                        if (sftpUploading) "⏳ Saving..." else "📅 Save to Schedule",
                        palette,
                        enabled = !sftpUploading && !uploading,
                        modifier = Modifier.weight(1f)
                    ) {
                        runSftpUploadBatch(saveForSchedule = true)
                    }
                    HubSecondaryButton(
                        "📤 Push SFTP Now",
                        palette,
                        enabled = !sftpUploading && !uploading,
                        modifier = Modifier.weight(1f)
                    ) {
                        runSftpUploadBatch(saveForSchedule = false)
                    }
                }
                Spacer(Modifier.height(6.dp))
                HubSecondaryButton(
                    "⚡ Scan & Auto-Submit SFTP Now",
                    palette,
                    enabled = !sftpUploading,
                    modifier = Modifier.fillMaxWidth()
                ) {
                    scope.launch {
                        val wf = if (isAcc2Sftp) "main-acc2.yml" else "main.yml"
                        runCatching {
                            ApiClient.triggerGhWorkflow(settings, wf, mapOf("run_mode" to "sftp_auto_submit"))
                            onNotify("⚡ SFTP Auto-Submit triggered!")
                        }.onFailure { onNotify("Trigger err: ${it.message}") }
                    }
                }
            }
        }

        item {
            HubCard(palette = palette) {
                HubSectionHeader("📦 Smart Archive Import (.ZIP)", badge = "Auto-Pair", palette = palette)
                Text("Auto-pairs EPS/AI/SVG + matching JPG preview & routes directly to Queue.", color = palette.muted, fontSize = 11.5.sp)
                Spacer(Modifier.height(8.dp))
                HubGoldButton(if (uploading) "Importing..." else "📦 Choose Archive (.zip)", palette, enabled = !uploading, modifier = Modifier.fillMaxWidth()) {
                    zipPicker.launch(arrayOf("application/zip", "application/x-zip-compressed", "*/*"))
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("📋 Queue Assets List", badge = "${queueItems.size} items", palette = palette)
                HubInput(searchQuery, { searchQuery = it }, "Search Queue", palette, placeholder = "Search by title, filename or keyword...")
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("all" to "All", "pending" to "Pending", "submitted" to "Submitted", "failed" to "Failed", "partial_failed" to "Partial").forEach { (id, lbl) ->
                        HubPill(lbl, statusFilter == id, palette) { statusFilter = id }
                    }
                }
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubPill("🧪 Test Gemini", false, palette) {
                        scope.launch { onNotify(ApiClient.testGeminiKey(settings)) }
                    }
                    HubPill("📥 Export CSV", false, palette) {
                        val csv = AppCatalog.buildMicrostockCsv(queueItems)
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "text/csv"
                            putExtra(Intent.EXTRA_SUBJECT, "automation-hub-queue.csv")
                            putExtra(Intent.EXTRA_TEXT, csv)
                        }
                        ctx.startActivity(Intent.createChooser(send, "Export Queue CSV"))
                    }
                    if (queueItems.isNotEmpty()) {
                        HubPill("🗑 Delete All", false, palette, accent = palette.red) { confirmDeleteAll = true }
                    }
                }
            }
        }
        item {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Text("Queue (${queueItems.size})", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    val missingMeta = queueItems.filter { !it.status.equals("submitted", ignoreCase = true) && (it.title.isBlank() || it.keywords.size < 5) }
                    if (missingMeta.isNotEmpty()) {
                        HubPill(if (bulkAiBusy) "AI..." else "✨ Bulk AI (${missingMeta.size})", true, palette, enabled = !bulkAiBusy) {
                            scope.launch {
                                bulkAiBusy = true
                                var updated = 0
                                var lastErr = ""
                                for ((idx, qi) in missingMeta.withIndex()) {
                                    runCatching {
                                        val (t, d, kws) = ApiClient.generateAiMetadata(settings, qi.fileName, qi.contentType)
                                        val patch = JSONObject().apply { put("title", t); put("description", d); put("keywords", JSONArray(kws)) }.toString()
                                        if (ApiClient.fbPatch(settings, "${qi.queueNode}/${qi.id}", patch)) updated++
                                        else lastErr = "Firebase PATCH failed"
                                    }.onFailure { lastErr = it.message ?: "AI error" }
                                    if (idx + 1 < missingMeta.size) kotlinx.coroutines.delay(350)
                                }
                                bulkAiBusy = false
                                val errNote = if (updated < missingMeta.size && lastErr.isNotBlank()) " ($lastErr)" else ""
                                onNotify("✨ Bulk AI filled $updated/${missingMeta.size} item(s)$errNote")
                                onRefresh()
                            }
                        }
                    }
                    val failedItems = queueItems.filter { q ->
                        q.status.contains("fail", ignoreCase = true) || q.siteStatuses.values.any { it.equals("failed", ignoreCase = true) }
                    }
                    if (failedItems.isNotEmpty()) {
                        HubPill("🔄 Retry Failed (${failedItems.size})", true, palette, accent = palette.green) {
                            scope.launch {
                                failedItems.forEach { fi ->
                                    val keptSr = JSONObject()
                                    fi.siteStatuses.forEach { (site, st) ->
                                        if (st.equals("submitted", true) || st.equals("uploaded", true) || st.equals("sftp_uploaded", true)) {
                                            keptSr.put(site, JSONObject().put("status", st))
                                        }
                                    }
                                    val nextSt = if (fi.fileUrl.isNotBlank()) "pending" else "sftp_ready"
                                    val body = JSONObject().apply {
                                        put("status", nextSt)
                                        put("retryCount", 0)
                                        put("error", "")
                                        put("siteResults", keptSr)
                                    }.toString()
                                    ApiClient.fbPatch(settings, "${fi.queueNode}/${fi.id}", body)
                                }
                                onNotify("🔄 Smart Retry queued for ${failedItems.size} item(s) (failed sites only)")
                                onRefresh()
                            }
                        }
                    }
                }
            }
        }

        val filteredQueue = queueItems.filter { q ->
            val stOk = when (statusFilter) {
                "all" -> true
                "failed" -> q.status.contains("fail")
                "pinned" -> q.pinned || q.scheduledDate.isNotBlank()
                else -> q.status == statusFilter
            }
            stOk && (searchQuery.isBlank() || q.title.contains(searchQuery, true) || q.fileName.contains(searchQuery, true) || q.keywords.any { it.contains(searchQuery, true) })
        }
        items(filteredQueue, key = { "${it.queueNode}_${it.id}" }) { q ->
            val isPinnedOrSched = q.pinned || q.scheduledDate.isNotBlank()
            val isFocused = highlightedId == q.id
            val cardBorder = if (isFocused || isPinnedOrSched) palette.gold else palette.border
            val siteLabels = mapOf(
                "adobe" to "Adobe",
                "shutterstock" to "Shutterstock",
                "pond5" to "Pond5",
                "freepik" to "Freepik",
                "vecteezy" to "Vecteezy",
                "istock" to "iStock"
            )
            val fmtLabel = q.fileFormat.ifBlank {
                if (q.fileName.contains(".")) q.fileName.substringAfterLast(".").uppercase() else q.contentType
            }
            val sizeLabel = formatBytesLabel(q.fileSize)
            val specText = listOf(fmtLabel, sizeLabel).filter { it.isNotBlank() }.joinToString(" · ")

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(16.dp))
                    .background(palette.card)
                    .border(if (isPinnedOrSched) 1.5.dp else 1.dp, cardBorder, RoundedCornerShape(16.dp))
                    .clickable { editingItem = q }
            ) {
                // 1. Top Full-Width Media Preview + Floating Status & Pin Badges (matches Web Panel)
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(172.dp)
                        .background(palette.cardAlt)
                ) {
                    QueueMediaThumbnail(
                        item = q,
                        palette = palette,
                        modifier = Modifier.fillMaxSize(),
                        cornerRadius = 0.dp,
                        onClick = { previewingItem = q }
                    )
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .align(Alignment.TopStart)
                            .padding(10.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        StatusPill(q.status, palette)
                        if (isPinnedOrSched) {
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(palette.gold)
                                    .padding(horizontal = 9.dp, vertical = 3.dp)
                            ) {
                                Text(
                                    if (q.scheduledDate.isNotBlank()) "📌 ${q.scheduledDate.take(10)}" else "📌 Pinned",
                                    color = Color(0xFF111111),
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.ExtraBold
                                )
                            }
                        }
                    }
                }

                // 2. Card Body: Full Title, Type + Filename, Spec + SEO Bar, 2-Col Site Chips, Action Row
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text(
                        text = q.title.ifBlank { q.fileName },
                        color = palette.text,
                        fontWeight = FontWeight.ExtraBold,
                        fontSize = 14.sp,
                        lineHeight = 19.sp,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis
                    )

                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(6.dp))
                                .background(palette.goldSoft)
                                .border(1.dp, palette.gold.copy(alpha = 0.45f), RoundedCornerShape(6.dp))
                                .padding(horizontal = 7.dp, vertical = 2.dp)
                        ) {
                            Text(
                                text = q.contentType.ifBlank { "ASSET" } + if (q.isAI) " · AI" else "",
                                color = palette.gold,
                                fontSize = 10.sp,
                                fontWeight = FontWeight.ExtraBold
                            )
                        }
                        Text(
                            text = q.fileName,
                            color = palette.muted,
                            fontSize = 11.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f)
                        )
                    }

                    // Spec + SEO Bar
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .background(palette.cardAlt)
                            .border(1.dp, palette.border, RoundedCornerShape(10.dp))
                            .padding(horizontal = 10.dp, vertical = 6.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = specText.ifBlank { q.contentType },
                            color = palette.muted,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                        SeoScorePill(q.title, q.keywords, palette)
                    }

                    // 2-Column Site Status Chips Grid (matches Web Panel .queue-sites-grid)
                    if (q.targets.isNotEmpty()) {
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            q.targets.chunked(2).forEach { pair ->
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    pair.forEach { t ->
                                        val st = q.siteStatuses[t]
                                        val isDone = st.equals("submitted", ignoreCase = true)
                                        val isReady = st.equals("uploaded", ignoreCase = true) || st.equals("sftp_uploaded", ignoreCase = true)
                                        val isFail = !st.isNullOrBlank() && !isDone && !isReady
                                        val chipColor = when {
                                            isDone -> palette.green
                                            isReady -> palette.gold
                                            isFail -> palette.red
                                            else -> palette.muted
                                        }
                                        val stLabel = when {
                                            isDone -> "Done"
                                            isReady -> "SFTP Ready"
                                            isFail -> "Failed"
                                            else -> "Queued"
                                        }
                                        val pLogo = AppCatalog.platforms.find { it.id == t }
                                        Row(
                                            modifier = Modifier
                                                .weight(1f)
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(if (isDone || isReady || isFail) chipColor.copy(alpha = 0.12f) else palette.cardAlt)
                                                .border(1.dp, if (isDone || isReady || isFail) chipColor.copy(alpha = 0.45f) else palette.border, RoundedCornerShape(8.dp))
                                                .padding(horizontal = 7.dp, vertical = 5.dp),
                                            horizontalArrangement = Arrangement.Center,
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Row(
                                                verticalAlignment = Alignment.CenterVertically,
                                                horizontalArrangement = Arrangement.spacedBy(5.dp)
                                            ) {
                                                Box(
                                                    modifier = Modifier
                                                        .size(6.dp)
                                                        .clip(RoundedCornerShape(999.dp))
                                                        .background(chipColor)
                                                )
                                                if (pLogo != null) {
                                                    PlatformBadgeIcon(pLogo, 18)
                                                } else {
                                                    Text(
                                                        text = t.take(2).uppercase(),
                                                        color = palette.text,
                                                        fontSize = 10.sp,
                                                        fontWeight = FontWeight.ExtraBold
                                                    )
                                                }
                                            }
                                            Spacer(Modifier.width(5.dp))
                                            Text(
                                                text = stLabel,
                                                color = chipColor,
                                                fontSize = 10.sp,
                                                fontWeight = FontWeight.ExtraBold
                                            )
                                        }
                                    }
                                    if (pair.size == 1) Spacer(Modifier.weight(1f))
                                }
                            }
                        }
                    }

                    // Action Buttons Row (matches Web Panel .queue-actions)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        if (q.status.contains("fail", ignoreCase = true) || q.siteStatuses.values.any { it.equals("failed", ignoreCase = true) }) {
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(9.dp))
                                    .background(palette.green.copy(alpha = 0.14f))
                                    .border(1.dp, palette.green.copy(alpha = 0.45f), RoundedCornerShape(9.dp))
                                    .clickable {
                                        scope.launch {
                                            val keptSr = JSONObject()
                                            val retryNames = mutableListOf<String>()
                                            q.targets.forEach { t ->
                                                val st = q.siteStatuses[t] ?: ""
                                                if (st.equals("submitted", true) || st.equals("uploaded", true) || st.equals("sftp_uploaded", true)) {
                                                    keptSr.put(t, JSONObject().put("status", st))
                                                } else {
                                                    retryNames.add(t)
                                                }
                                            }
                                            val nextSt = if (q.fileUrl.isNotBlank()) "pending" else "sftp_ready"
                                            val body = JSONObject().apply {
                                                put("status", nextSt)
                                                put("retryCount", 0)
                                                put("error", "")
                                                put("siteResults", keptSr)
                                            }.toString()
                                            ApiClient.fbPatch(settings, "${q.queueNode}/${q.id}", body)
                                            val lbl = if (retryNames.isNotEmpty()) retryNames.joinToString(", ") else q.fileName
                                            onNotify("🔄 Retry Failed Only: $lbl")
                                            onRefresh()
                                        }
                                    }
                                    .padding(vertical = 7.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text("🔄 Retry Failed", color = palette.green, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold)
                            }
                        }
                        if (q.status != "submitted") {
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(9.dp))
                                    .background(if (isPinnedOrSched) palette.goldSoft else palette.cardAlt)
                                    .border(1.dp, if (isPinnedOrSched) palette.gold else palette.border, RoundedCornerShape(9.dp))
                                    .clickable { pinningItem = q }
                                    .padding(vertical = 7.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    if (q.scheduledDate.isNotBlank()) "📌 ${q.scheduledDate.drop(5).take(5)}" else "📌 Pin",
                                    color = if (isPinnedOrSched) palette.gold else palette.text,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.ExtraBold
                                )
                            }
                        }
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(9.dp))
                                .background(palette.cardAlt)
                                .border(1.dp, palette.border, RoundedCornerShape(9.dp))
                                .clickable { editingItem = q }
                                .padding(vertical = 7.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Text("✏️ Edit", color = palette.text, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold)
                        }
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(9.dp))
                                .background(palette.red.copy(alpha = 0.12f))
                                .border(1.dp, palette.red.copy(alpha = 0.4f), RoundedCornerShape(9.dp))
                                .clickable {
                                    scope.launch {
                                        if (q.r2Key.isNotBlank()) ApiClient.deleteFromR2(settings, q.r2Key)
                                        ApiClient.fbDelete(settings, "${q.queueNode}/${q.id}")
                                        onNotify("🗑️ Deleted ${q.fileName}")
                                        onRefresh()
                                    }
                                }
                                .padding(vertical = 7.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Text("🗑️ Delete", color = palette.red, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold)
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
    var description by remember(item.id) { mutableStateOf(item.description) }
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
                HubInput(title, { title = it }, "Title", palette)
                HubInput(description, { description = it }, "Description", palette, minLines = 2, maxLines = 3)
                HubInput(kwText, { kwText = it }, "Keywords", palette, minLines = 3, maxLines = 5)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    (if (settings.activeAccountId == "acc2") AppCatalog.platforms.filter { it.id == "adobe" } else AppCatalog.platforms).forEach { pl ->
                        val ok = pl.id in allowed
                        HubPill(pl.shortCode, ok && pl.id in targets, palette, enabled = ok, dotColor = pl.color) {
                            targets = if (pl.id in targets) targets - pl.id else targets + pl.id
                        }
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
            HubGoldButton(if (saving) "Saving..." else "Save", palette, enabled = !saving) {
                scope.launch {
                    saving = true
                    val clean = AppCatalog.sanitizeKeywords(kwText.split(","))
                    val patch = JSONObject().apply {
                        put("title", title.trim()); put("description", description.trim().ifBlank { title.trim() })
                        put("keywords", JSONArray(clean)); put("targets", JSONArray(targets.toList()))
                    }.toString()
                    val ok = ApiClient.fbPatch(settings, "${item.queueNode}/${item.id}", patch)
                    saving = false
                    if (ok) onSaved() else onError("Failed to save item")
                }
            }
        },
        dismissButton = {
            HubSecondaryButton("Cancel", palette, onClick = onDismiss)
        }
    )
}

@Composable
fun KpiMiniCard(label: String, value: String, icon: ImageVector, palette: HubPalette, modifier: Modifier = Modifier) {
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(palette.card)
            .border(1.dp, palette.border, RoundedCornerShape(16.dp))
            .padding(12.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(label, color = palette.muted, fontSize = 9.5.sp, fontWeight = FontWeight.ExtraBold, maxLines = 1)
            Spacer(Modifier.height(4.dp))
            Text(value, color = palette.text, fontSize = 19.sp, fontWeight = FontWeight.Black, maxLines = 1)
        }
        Box(
            modifier = Modifier
                .size(34.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(Brush.linearGradient(listOf(Color(0xFFFFD13B), Color(0xFFF5A600)))),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, contentDescription = null, tint = Color.Black, modifier = Modifier.size(18.dp))
        }
    }
}

private fun isVideoAsset(item: QueueItem): Boolean {
    val ext = item.fileName.substringAfterLast('.', "").lowercase()
    return item.contentType.equals("VIDEO", true) ||
        item.contentType.equals("MOTION", true) ||
        ext in setOf("mp4", "mov", "webm", "m4v")
}

private fun isImageAsset(item: QueueItem): Boolean {
    val ext = item.fileName.substringAfterLast('.', "").lowercase()
    return item.contentType.equals("PHOTO", true) ||
        ext in setOf("jpg", "jpeg", "png", "webp", "svg")
}

private fun isVectorAsset(item: QueueItem): Boolean {
    val ext = item.fileName.substringAfterLast('.', "").lowercase()
    return item.contentType.equals("VECTOR", true) ||
        ext in setOf("svg", "eps", "ai")
}

private fun isAiOrPdfVector(item: QueueItem): Boolean {
    val ext = item.fileName.substringAfterLast('.', "").lowercase()
    return ext in setOf("ai", "pdf")
}

private fun renderPdfVectorThumb(ctx: android.content.Context, urlStr: String): Bitmap? {
    return runCatching {
        val tmp = File(ctx.cacheDir, "vec_${urlStr.hashCode()}.pdf")
        if (!tmp.exists() || tmp.length() < 64L) {
            val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                connectTimeout = 10000
                readTimeout = 15000
                setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36")
            }
            try {
                if (conn.responseCode !in 200..299) return null
                conn.inputStream.use { inp -> tmp.outputStream().use { out -> inp.copyTo(out) } }
            } finally {
                conn.disconnect()
            }
        }
        val pfd = ParcelFileDescriptor.open(tmp, ParcelFileDescriptor.MODE_READ_ONLY)
        pfd.use { fd ->
            PdfRenderer(fd).use { renderer ->
                if (renderer.pageCount <= 0) return null
                renderer.openPage(0).use { page ->
                    val maxDim = 640
                    val scale = minOf(maxDim.toFloat() / page.width.coerceAtLeast(1), maxDim.toFloat() / page.height.coerceAtLeast(1))
                    val w = (page.width * scale).toInt().coerceAtLeast(120)
                    val h = (page.height * scale).toInt().coerceAtLeast(120)
                    val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                    val canvas = Canvas(bmp)
                    canvas.drawColor(android.graphics.Color.WHITE)
                    page.render(bmp, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    bmp
                }
            }
        }
    }.getOrNull()
}

private fun formatBytesLabel(raw: String): String {
    val t = raw.trim()
    if (t.isBlank()) return ""
    val bytes = t.toLongOrNull() ?: return t
    return when {
        bytes >= 1024L * 1024L * 1024L -> String.format(Locale.US, "%.2f GB", bytes / (1024.0 * 1024.0 * 1024.0))
        bytes >= 1024L * 1024L -> String.format(Locale.US, "%.2f MB", bytes / (1024.0 * 1024.0))
        bytes >= 1024L -> String.format(Locale.US, "%.1f KB", bytes / 1024.0)
        else -> "$bytes B"
    }
}

private val videoThumbCache = java.util.concurrent.ConcurrentHashMap<String, Bitmap>()

private fun buildVideoPreviewHtml(videoUrl: String, interactive: Boolean): String {
    val safeUrl = videoUrl
        .replace("&", "&amp;")
        .replace("\"", "&quot;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
    val attrs = if (interactive) {
        "controls autoplay loop playsinline preload=\"auto\""
    } else {
        "muted playsinline preload=\"metadata\""
    }
    val fit = if (interactive) "contain" else "cover"
    val srcVal = if (interactive) safeUrl else "$safeUrl#t=0.8"
    return """<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1"></head>
<body style="margin:0;padding:0;background:#141414;overflow:hidden;width:100vw;height:100vh;">
<video id="v" src="$srcVal" $attrs style="width:100%;height:100%;object-fit:$fit;display:block;background:#141414;"></video>
<script>
(function(){
  var v = document.getElementById('v');
  var notified = false;
  function notify(){ if(!notified){ notified = true; try{ if(window.AndroidThumb) window.AndroidThumb.onReady(); }catch(e){} } }
  v.addEventListener('loadeddata', function(){
    if (!${if (interactive) "true" else "false"}) {
      try { if (v.duration && isFinite(v.duration) && v.duration > 1.2) v.currentTime = Math.min(1.0, v.duration * 0.25); } catch(e){}
    }
    notify();
  });
  v.addEventListener('seeked', notify);
  v.addEventListener('canplay', notify);
  v.addEventListener('error', notify);
  setTimeout(notify, 4000);
})();
</script>
</body></html>"""
}

@Composable
private fun ChromiumVideoPreview(
    videoUrl: String,
    interactive: Boolean,
    modifier: Modifier = Modifier,
    onReady: () -> Unit = {}
) {
    val htmlContent = remember(videoUrl, interactive) { buildVideoPreviewHtml(videoUrl, interactive) }
    val baseOrigin = remember(videoUrl) {
        runCatching {
            val u = URL(videoUrl)
            "${u.protocol}://${u.host}/"
        }.getOrDefault("https://localhost/")
    }
    AndroidView(
        modifier = modifier,
        factory = { context ->
            WebView(context).apply {
                setBackgroundColor(android.graphics.Color.parseColor("#141414"))
                isVerticalScrollBarEnabled = false
                isHorizontalScrollBarEnabled = false
                if (!interactive) {
                    isClickable = false
                    isFocusable = false
                    isFocusableInTouchMode = false
                }
                settings.apply {
                    javaScriptEnabled = true
                    domStorageEnabled = true
                    mediaPlaybackRequiresUserGesture = false
                    loadsImagesAutomatically = true
                    mixedContentMode = WebSettings.MIXED_CONTENT_ALWAYS_ALLOW
                    cacheMode = WebSettings.LOAD_DEFAULT
                    useWideViewPort = true
                    loadWithOverviewMode = true
                }
                webChromeClient = WebChromeClient()
                webViewClient = WebViewClient()
                addJavascriptInterface(object {
                    @JavascriptInterface
                    fun onReady() {
                        post { onReady() }
                    }
                }, "AndroidThumb")
                loadDataWithBaseURL(baseOrigin, htmlContent, "text/html", "utf-8", null)
            }
        },
        onRelease = { wv ->
            runCatching {
                wv.stopLoading()
                wv.loadUrl("about:blank")
                wv.destroy()
            }
        }
    )
}

@Composable
private fun QueueMediaThumbnail(
    item: QueueItem,
    palette: HubPalette,
    modifier: Modifier = Modifier.size(62.dp),
    cornerRadius: androidx.compose.ui.unit.Dp = 10.dp,
    onClick: () -> Unit
) {
    val ctx = LocalContext.current
    val isVid = isVideoAsset(item)
    val isVec = isVectorAsset(item)
    val isAiVec = isAiOrPdfVector(item)
    val directImgUrl = when {
        item.thumbUrl.isNotBlank() -> item.thumbUrl
        item.previewUrl.isNotBlank() -> item.previewUrl
        isImageAsset(item) && item.fileUrl.isNotBlank() -> item.fileUrl
        else -> ""
    }
    var renderedFrame by remember(item.fileUrl) { mutableStateOf(videoThumbCache[item.fileUrl]) }
    var webVidReady by remember(item.fileUrl) { mutableStateOf(false) }

    val mediaImageLoader = remember(ctx) {
        ImageLoader.Builder(ctx)
            .components {
                add(SvgDecoder.Factory())
            }
            .crossfade(true)
            .build()
    }

    // Native PDF-stream vector preview for Adobe Illustrator (.ai) files
    LaunchedEffect(item.fileUrl, isAiVec, directImgUrl) {
        if (isAiVec && directImgUrl.isBlank() && item.fileUrl.isNotBlank() && renderedFrame == null) {
            val bmp = withContext(Dispatchers.IO) { renderPdfVectorThumb(ctx, item.fileUrl) }
            if (bmp != null) {
                videoThumbCache[item.fileUrl] = bmp
                renderedFrame = bmp
            }
        }
    }

    Box(
        modifier = modifier
            .clip(RoundedCornerShape(cornerRadius))
            .background(if (isVec && (directImgUrl.isNotBlank() || renderedFrame != null)) Color(0xFFF6F6F8) else palette.cardAlt)
            .clickable { onClick() },
        contentAlignment = Alignment.Center
    ) {
        when {
            directImgUrl.isNotBlank() -> {
                AsyncImage(
                    model = ImageRequest.Builder(ctx)
                        .data(directImgUrl)
                        .addHeader("User-Agent", "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36")
                        .crossfade(true)
                        .build(),
                    imageLoader = mediaImageLoader,
                    contentDescription = item.fileName,
                    contentScale = if (isVec) ContentScale.Fit else ContentScale.Crop,
                    modifier = Modifier.fillMaxSize()
                )
            }
            renderedFrame != null -> {
                val safeBmp = renderedFrame
                if (safeBmp != null) Image(
                    bitmap = safeBmp.asImageBitmap(),
                    contentDescription = item.fileName,
                    contentScale = if (isVec) ContentScale.Fit else ContentScale.Crop,
                    modifier = Modifier.fillMaxSize()
                )
            }
            isVid && item.fileUrl.isNotBlank() -> {
                // Uses Android Chromium WebView <video> (same engine as PC Web Panel — plays 4K 60fps R2 MP4s!)
                ChromiumVideoPreview(
                    videoUrl = item.fileUrl,
                    interactive = false,
                    modifier = Modifier.fillMaxSize(),
                    onReady = { webVidReady = true }
                )
                // Transparent Compose touch shield so LazyColumn scrolls smoothly and taps open preview dialog
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .clickable { onClick() }
                )
            }
            else -> {
                Text(
                    item.contentType.ifBlank { "ASSET" },
                    color = palette.gold,
                    fontWeight = FontWeight.Black,
                    fontSize = 14.sp
                )
            }
        }
        if (isVid) {
            val hasThumb = webVidReady || renderedFrame != null || directImgUrl.isNotBlank()
            Box(
                modifier = Modifier
                    .size(46.dp)
                    .clip(RoundedCornerShape(999.dp))
                    .background(Color.Black.copy(alpha = if (hasThumb) 0.50f else 0.70f))
                    .border(1.5.dp, Color.White.copy(alpha = 0.85f), RoundedCornerShape(999.dp)),
                contentAlignment = Alignment.Center
            ) {
                if (!hasThumb && item.fileUrl.isNotBlank()) {
                    CircularProgressIndicator(
                        color = palette.gold,
                        strokeWidth = 2.dp,
                        modifier = Modifier.size(38.dp)
                    )
                }
                Icon(
                    Icons.Rounded.PlayArrow,
                    contentDescription = "Play Preview",
                    tint = Color.White,
                    modifier = Modifier.size(26.dp)
                )
            }
        }
    }
}

@Composable
private fun MediaPreviewDialog(
    item: QueueItem,
    palette: HubPalette,
    onDismiss: () -> Unit
) {
    val ctx = LocalContext.current
    val isVid = isVideoAsset(item)
    val isVec = isVectorAsset(item)
    val previewImg = item.thumbUrl.ifBlank { item.previewUrl.ifBlank { if (isImageAsset(item)) item.fileUrl else "" } }
    val cachedAiBmp = remember(item.fileUrl) { videoThumbCache[item.fileUrl] }
    val dialogImageLoader = remember(ctx) {
        ImageLoader.Builder(ctx)
            .components { add(SvgDecoder.Factory()) }
            .crossfade(true)
            .build()
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = palette.card,
        title = {
            Text(
                item.title.ifBlank { item.fileName },
                color = palette.text,
                fontWeight = FontWeight.ExtraBold,
                fontSize = 14.sp,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (isVid && item.fileUrl.isNotBlank()) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(220.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(Color.Black),
                        contentAlignment = Alignment.Center
                    ) {
                        ChromiumVideoPreview(
                            videoUrl = item.fileUrl,
                            interactive = true,
                            modifier = Modifier.fillMaxSize()
                        )
                    }
                } else if (previewImg.isNotBlank()) {
                    AsyncImage(
                        model = ImageRequest.Builder(ctx)
                            .data(previewImg)
                            .addHeader("User-Agent", "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36")
                            .crossfade(true)
                            .build(),
                        imageLoader = dialogImageLoader,
                        contentDescription = item.fileName,
                        contentScale = ContentScale.Fit,
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(240.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(if (isVec) Color(0xFFF6F6F8) else Color.Black)
                    )
                } else if (cachedAiBmp != null) {
                    Image(
                        bitmap = cachedAiBmp.asImageBitmap(),
                        contentDescription = item.fileName,
                        contentScale = ContentScale.Fit,
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(240.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(Color(0xFFF6F6F8))
                    )
                } else {
                    Text("No visual preview available for ${item.fileName}", color = palette.muted, fontSize = 12.sp)
                }
                Text(
                    "${item.fileFormat.ifBlank { item.contentType }} · ${formatBytesLabel(item.fileSize)}".trim(' ', '·'),
                    color = palette.muted,
                    fontSize = 11.5.sp
                )
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) {
                Text("Close", color = palette.gold, fontWeight = FontWeight.Bold)
            }
        }
    )
}
