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
import androidx.compose.foundation.Canvas as ComposeCanvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.style.TextAlign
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
import android.speech.tts.TextToSpeech

private fun bnDigits(v: Any): String =
    v.toString().map { c -> if (c.isDigit()) "০১২৩৪৫৬৭৮৯"[c.digitToInt()] else c }.joinToString("")

private fun bnMoney(v: Double): String {
    val n = maxOf(0.0, v)
    val whole = n.toLong()
    val cents = Math.round((n - whole) * 100).toInt()
    return when {
        cents == 100 -> bnDigits(whole + 1) + " ডলার"
        cents > 0 -> bnDigits(whole) + " দশমিক " + bnDigits(cents.toString().padStart(2, '0')) + " ডলার"
        else -> bnDigits(whole) + " ডলার"
    }
}

// v3.0.28 Daily Voice Summary text (Bangla, real data only; mirrors panel).
private fun buildVoiceSummaryBn(
    hasEarnings: Boolean,
    todayCount: Int, todayAmount: Double,
    yesterdayCount: Int, yesterdayAmount: Double,
    monthTotal: Double, goal: Double,
    queuePending: Int,
    healthWarnings: List<String>,
    payoutReady: List<String>
): String {
    val hour = Calendar.getInstance(TimeZone.getTimeZone("Asia/Dhaka")).get(Calendar.HOUR_OF_DAY)
    val greet = when (hour) {
        in 5..11 -> "শুভ সকাল"
        in 12..16 -> "শুভ দুপুর"
        in 17..20 -> "শুভ সন্ধ্যা"
        else -> "শুভ রাত"
    }
    val parts = mutableListOf("$greet, মনজুরুল।")
    if (!hasEarnings) {
        parts += "এখনো আর্নিংসের ডেটা অ্যাপে আসেনি, বট রান হলে সারাংশ শোনানো যাবে।"
    } else {
        parts += if (todayCount > 0 || todayAmount > 0)
            "আজ এখন পর্যন্ত ${bnDigits(todayCount)}টি সেল থেকে আয় ${bnMoney(todayAmount)}।"
        else "আজ এখন পর্যন্ত কোনো সেল রেকর্ড হয়নি।"
        parts += if (yesterdayCount > 0 || yesterdayAmount > 0)
            "গতকাল ${bnDigits(yesterdayCount)}টি সেল থেকে আয় ছিল ${bnMoney(yesterdayAmount)}।"
        else "গতকাল কোনো সেল রেকর্ড হয়নি।"
        parts += "এই মাসে এখন পর্যন্ত মোট আয় ${bnMoney(monthTotal)}।"
        if (goal > 0) {
            val pct = minOf(100, Math.round(monthTotal / goal * 100).toInt())
            parts += if (monthTotal >= goal) "মাসের লক্ষ্য ${bnMoney(goal)} পূরণ হয়ে গেছে।"
            else "মাসের লক্ষ্য ${bnMoney(goal)}-এর ${bnDigits(pct)} শতাংশ পূরণ হয়েছে।"
        }
        if (payoutReady.isNotEmpty())
            parts += payoutReady.joinToString(", ") + "-এ পেআউটের টাকা তৈরি আছে।"
    }
    parts += if (queuePending > 0) "কিউতে ${bnDigits(queuePending)}টি ফাইল অপেক্ষা করছে।"
    else "কিউতে কোনো ফাইল অপেক্ষা করছে না।"
    if (healthWarnings.isNotEmpty())
        parts += "সতর্কতা: " + healthWarnings.joinToString(", ") + "-এর সেশন চেক করা দরকার।"
    return parts.joinToString(" ")
}

private fun dhakaGreeting(): String {
    val hr = Calendar.getInstance(TimeZone.getTimeZone("Asia/Dhaka")).get(Calendar.HOUR_OF_DAY)
    return when {
        hr in 5..11 -> "Good morning"
        hr in 12..16 -> "Good afternoon"
        hr in 17..20 -> "Good evening"
        else -> "Good night"
    }
}

private fun fmtTime12(hhmm: String): String {
    val parts = hhmm.split(":")
    val h = parts.getOrNull(0)?.toIntOrNull() ?: 10
    val m = parts.getOrNull(1)?.toIntOrNull() ?: 0
    val ap = if (h >= 12) "PM" else "AM"
    val h12 = if (h % 12 == 0) 12 else h % 12
    return "$h12:${m.toString().padStart(2, '0')} $ap"
}

private fun fmtRunTimeDhaka(iso: String): String {
    return try {
        val parser = java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US)
        parser.timeZone = TimeZone.getTimeZone("UTC")
        val date = parser.parse(iso) ?: return ""
        val fmt = java.text.SimpleDateFormat("hh:mm a", Locale.US)
        fmt.timeZone = TimeZone.getTimeZone("Asia/Dhaka")
        fmt.format(date)
    } catch (_: Exception) {
        ""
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
    onToggleSchedule: () -> Unit = {},
    accountName: String = "Account 1 (Main)",
    lockedSites: Set<String> = emptySet(),
    ghRuns: List<GhRun> = emptyList(),
    onRunNow: () -> Unit = {},
    onOpenControl: () -> Unit = {},
    onOpenSchedule: () -> Unit = {},
    alertsUnread: Int = 0,
    healthBad: Int = 0,
    monthlyGoal: Double = 0.0,
    recentSales: List<SaleItem> = emptyList(),
    dailyPoints: List<DailyPoint> = emptyList()
) {
    // v3.0.13 dashboard: reference layout, same data/functions as before.
    val unlockedEarnings = siteEarnings.filter { it.id !in lockedSites }
    val totalAvail = unlockedEarnings.sumOf { it.available }
    val totalLifetime = unlockedEarnings.sumOf { it.total }
    val pendingCnt = queueItems.count { it.status == "pending" || it.status == "partial_failed" }
    val submittedItems = queueItems.filter { it.status == "submitted" }
    val submittedCnt = submittedItems.size
    var countdownTick by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) { while (true) { countdownTick = System.currentTimeMillis(); kotlinx.coroutines.delay(30000L) } }
    val countdown = remember(scheduleTime, countdownTick) { computeDhakaCountdown(scheduleTime, countdownTick) }
    val eyebrow = remember(accountName) {
        var txt = accountName.replace(Regex("\\s*\\(([^)]+)\\)\\s*"), " · $1").trim().uppercase()
        if (txt.isBlank()) txt = "ACCOUNT 1 · MAIN STUDIO"
        if (txt == "ACCOUNT 1 · MAIN") txt = "ACCOUNT 1 · MAIN STUDIO"
        txt
    }
    // No submitted timestamp exists in the queue model (createdAt = queued
    // date only), so this is the honest all-time total, not "Today".
    val submittedPlatforms = remember(queueItems) {
        val labels = linkedMapOf(
            "adobe" to "Adobe", "shutterstock" to "Shutterstock", "pond5" to "Pond5",
            "freepik" to "Freepik", "vecteezy" to "Vecteezy", "istock" to "iStock"
        )
        val found = mutableSetOf<String>()
        submittedItems.forEach { q ->
            val done = q.siteStatuses.filterValues {
                it.lowercase() in setOf("submitted", "uploaded", "sftp_uploaded")
            }.keys
            (if (done.isNotEmpty()) done else q.targets.toSet()).forEach { k ->
                if (labels.containsKey(k)) found.add(k)
            }
        }
        labels.keys.filter { it in found }.joinToString(" · ") { labels[it] ?: it }
    }
    val platformRows = AppCatalog.platforms.map { pInfo ->
        val earning = siteEarnings.firstOrNull { it.id == pInfo.id }
        val isLocked = pInfo.id in lockedSites
        val isLive = !isLocked && !pInfo.harPending && earning?.synced == true
        val statusTxt = when {
            isLocked -> "Locked"
            isLive -> "Live"
            pInfo.harPending -> "Paused"
            earning?.synced == true -> "Live"
            else -> "Pending"
        }
        Triple(pInfo, earning, isLive to statusTxt)
    }
    val liveCount = platformRows.count { it.third.first }
    val pausedCount = platformRows.size - liveCount
    val greenValue = if (palette.isDark) Color(0xFF34D399) else palette.green

    LazyColumn(
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 96.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item {
            // v3.0.57 Panel-Matched Split Hero Header (MJ Studio Card Left + Dark Dual-Ring Clock Right)
            var clockTick by remember { mutableStateOf(0) }
            LaunchedEffect(Unit) { while (true) { kotlinx.coroutines.delay(1000L); clockTick++ } }
            val dhakaTz = remember { TimeZone.getTimeZone("Asia/Dhaka") }
            val cal = remember(clockTick) { Calendar.getInstance(dhakaTz) }
            val nowDate = cal.time
            val hour24 = cal.get(Calendar.HOUR_OF_DAY)
            val greetEyebrow = when {
                hour24 < 12 -> "GOOD MORNING"
                hour24 < 17 -> "GOOD AFTERNOON"
                else -> "GOOD EVENING"
            }
            val hhmmFmt = remember { java.text.SimpleDateFormat("hh:mm", Locale.US).apply { timeZone = dhakaTz } }
            val ampmFmt = remember { java.text.SimpleDateFormat("a", Locale.US).apply { timeZone = dhakaTz } }
            val dateShortFmt = remember { java.text.SimpleDateFormat("EEE, MMM d", Locale.US).apply { timeZone = dhakaTz } }
            val minuteVal = cal.get(Calendar.MINUTE)
            val secondVal = cal.get(Calendar.SECOND)
            val minSweep = ((minuteVal + secondVal / 60f) / 60f) * 360f
            val secSweep = (secondVal / 60f) * 360f
            val chipBg = if (palette.isDark) Color(0xFF2A2840) else Color(0xFFE3DFF8)
            val primaryBtnBg = if (palette.isDark) Color(0xFFA89CFE) else Color(0xFF5A4BDA)
            val primaryBtnText = if (palette.isDark) Color(0xFF0E0F14) else Color.White
            Row(
                modifier = Modifier.fillMaxWidth().height(IntrinsicSize.Min)
                    .clip(RoundedCornerShape(24.dp))
                    .background(palette.card)
                    .border(1.dp, palette.border, RoundedCornerShape(24.dp)),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(
                    modifier = Modifier.weight(1f).padding(start = 16.dp, top = 16.dp, bottom = 16.dp, end = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    Box(
                        Modifier.clip(RoundedCornerShape(99.dp))
                            .background(chipBg)
                            .padding(horizontal = 10.dp, vertical = 3.dp)
                    ) {
                        Text(greetEyebrow, color = palette.gold, fontSize = 9.5.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 1.sp)
                    }
                    Text(
                        "Monjurul",
                        color = palette.text,
                        fontSize = 24.sp,
                        fontWeight = FontWeight.ExtraBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        "Main Studio · $pendingCnt in queue · $submittedCnt submitted",
                        color = palette.muted,
                        fontSize = 11.5.sp,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis
                    )
                    Spacer(Modifier.height(3.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                        Box(
                            Modifier.clip(RoundedCornerShape(99.dp))
                                .background(primaryBtnBg)
                                .clickable { onRunNow() }
                                .padding(horizontal = 13.dp, vertical = 7.dp)
                        ) {
                            Text("↑ Run now", color = primaryBtnText, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        }
                        Box(
                            Modifier.clip(RoundedCornerShape(99.dp))
                                .background(chipBg)
                                .border(1.dp, palette.border, RoundedCornerShape(99.dp))
                                .clickable { onOpenSchedule() }
                                .padding(horizontal = 11.dp, vertical = 7.dp)
                        ) {
                            Text("Schedule", color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
                // Docked Dark Dual-Ring Glowing Clock Panel (Exact Panel Match)
                Column(
                    modifier = Modifier.fillMaxHeight()
                        .background(
                            Brush.radialGradient(
                                colors = listOf(Color(0xFF132238), Color(0xFF0B0D18))
                            )
                        )
                        .padding(horizontal = 14.dp, vertical = 14.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center
                ) {
                    Box(modifier = Modifier.size(96.dp), contentAlignment = Alignment.Center) {
                        ComposeCanvas(modifier = Modifier.fillMaxSize()) {
                            val cx = size.width / 2f
                            val cy = size.height / 2f
                            val outerR = size.minDimension * 0.44f
                            val innerR = size.minDimension * 0.365f
                            val outerStroke = 2.4.dp.toPx()
                            val innerStroke = 4.0.dp.toPx()
                            drawCircle(color = Color.White.copy(alpha = 0.12f), radius = outerR, center = Offset(cx, cy), style = Stroke(outerStroke))
                            drawCircle(color = Color.White.copy(alpha = 0.09f), radius = innerR, center = Offset(cx, cy), style = Stroke(innerStroke))
                            val outerBrush = Brush.sweepGradient(listOf(Color(0xFF22D3EE), Color(0xFF8C7DF5), Color(0xFF22D3EE)))
                            val innerBrush = Brush.sweepGradient(listOf(Color(0xFF38BDF8), Color(0xFF22D3EE), Color(0xFFA89CFE), Color(0xFF38BDF8)))
                            drawArc(
                                brush = outerBrush,
                                startAngle = -90f,
                                sweepAngle = minSweep.coerceAtLeast(3f),
                                useCenter = false,
                                topLeft = Offset(cx - outerR, cy - outerR),
                                size = Size(outerR * 2f, outerR * 2f),
                                style = Stroke(width = outerStroke, cap = StrokeCap.Round)
                            )
                            drawArc(
                                brush = innerBrush,
                                startAngle = -90f,
                                sweepAngle = secSweep.coerceAtLeast(3f),
                                useCenter = false,
                                topLeft = Offset(cx - innerR, cy - innerR),
                                size = Size(innerR * 2f, innerR * 2f),
                                style = Stroke(width = innerStroke, cap = StrokeCap.Round)
                            )
                            val oRad = Math.toRadians((-90f + minSweep).toDouble())
                            val iRad = Math.toRadians((-90f + secSweep).toDouble())
                            val oDot = Offset((cx + outerR * kotlin.math.cos(oRad)).toFloat(), (cy + outerR * kotlin.math.sin(oRad)).toFloat())
                            val iDot = Offset((cx + innerR * kotlin.math.cos(iRad)).toFloat(), (cy + innerR * kotlin.math.sin(iRad)).toFloat())
                            drawCircle(color = Color(0xFF22D3EE).copy(alpha = 0.45f), radius = 4.5.dp.toPx(), center = oDot)
                            drawCircle(color = Color.White, radius = 2.4.dp.toPx(), center = oDot)
                            drawCircle(color = Color(0xFF38BDF8).copy(alpha = 0.45f), radius = 5.4.dp.toPx(), center = iDot)
                            drawCircle(color = Color.White, radius = 3.2.dp.toPx(), center = iDot)
                        }
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text(hhmmFmt.format(nowDate), color = Color.White, fontSize = 19.sp, fontWeight = FontWeight.ExtraBold)
                            Text(ampmFmt.format(nowDate).uppercase(), color = Color(0xFFA89CFE), fontSize = 9.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp)
                        }
                    }
                    Spacer(Modifier.height(4.dp))
                    Text(dateShortFmt.format(nowDate), color = Color(0xFFF6F6FE).copy(alpha = 0.85f), fontSize = 10.sp, fontWeight = FontWeight.SemiBold)
                    Text("BDT · DHAKA", color = Color(0xFF67E8F9), fontSize = 8.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.9.sp)
                }
            }
        }

        item {
            // v3.0.35 monu SectionCard Stock Earnings: EarnMiniCards 2-col + All/Open
            Column(
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(26.dp))
                    .background(palette.card).border(1.dp, palette.border, RoundedCornerShape(20.dp))
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Box(Modifier.size(30.dp).clip(RoundedCornerShape(9.dp)).background(palette.gold), contentAlignment = Alignment.Center) {
                        Icon(Icons.Rounded.Payments, contentDescription = null, tint = Color.White, modifier = Modifier.size(17.dp))
                    }
                    Text("Stock Earnings", color = palette.text, style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
                    Text(String.format(Locale.US, "$%.2f lifetime", totalLifetime), color = palette.muted, fontSize = 11.5.sp)
                }
                platformRows.chunked(2).forEach { pair ->
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        pair.forEach { (pInfo, earning, liveStatus) ->
                            val avail = earning?.available ?: 0.0
                            val thr = earning?.threshold ?: 25.0
                            val vals = dailyPoints.takeLast(14).map { pt ->
                                when (pInfo.id) {
                                    "adobe" -> pt.adobe; "shutterstock" -> pt.shutterstock; "pond5" -> pt.pond5
                                    "freepik" -> pt.freepik; "vecteezy" -> pt.vecteezy; else -> pt.istock
                                }
                            }
                            Column(
                                modifier = Modifier.weight(1f).clip(RoundedCornerShape(16.dp))
                                    .border(1.dp, palette.border, RoundedCornerShape(16.dp))
                                    .clickable { onOpenEarnings() }.padding(14.dp),
                                verticalArrangement = Arrangement.spacedBy(4.dp)
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Text(if (pInfo.id == "istock") "iStock" else pInfo.name, color = palette.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                                    Box(Modifier.clip(RoundedCornerShape(99.dp)).background(if (palette.isDark) palette.cardAlt else Color(0xFFE3DFF8)).padding(horizontal = 7.dp, vertical = 1.dp)) {
                                        Text(pInfo.id.take(2).uppercase(), color = palette.gold, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                                    }
                                }
                                Text(String.format(Locale.US, "$%.2f", avail), color = palette.text, style = MaterialTheme.typography.headlineSmall)
                                Box(Modifier.fillMaxWidth().height(6.dp).clip(RoundedCornerShape(99.dp)).background(if (palette.isDark) palette.cardAlt else Color(0xFFE4E2EF))) {
                                    Box(Modifier.fillMaxWidth((if (thr > 0) (avail / thr).toFloat() else 0f).coerceIn(0f, 1f)).height(6.dp)
                                        .clip(RoundedCornerShape(99.dp)).background(palette.gold))
                                }
                                if (vals.size > 1) {
                                    ComposeCanvas(Modifier.fillMaxWidth().height(30.dp)) {
                                        val mx = (vals.maxOrNull() ?: 0.01).coerceAtLeast(0.01)
                                        val path = Path()
                                        vals.forEachIndexed { i, v ->
                                            val x = size.width * i / (vals.size - 1)
                                            val y = size.height - (v / mx).toFloat() * (size.height - 4f) - 2f
                                            if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
                                        }
                                        drawPath(path, Color(0xFF5A4BDA), style = androidx.compose.ui.graphics.drawscope.Stroke(width = 2.5f, cap = StrokeCap.Round))
                                    }
                                }
                                Text("${earning?.downloads ?: 0} sales · ${liveStatus.second}", color = palette.muted, style = MaterialTheme.typography.labelSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                        if (pair.size == 1) Spacer(Modifier.weight(1f))
                    }
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text("All platforms  " + String.format(Locale.US, "$%.2f", totalAvail), color = palette.text, fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold)
                    Text("Open Earnings ›", color = Color(0xFF5A4BDA), fontSize = 13.sp, fontWeight = FontWeight.Bold,
                        modifier = Modifier.clickable { onOpenEarnings() })
                }
            }
        }

        item {
            // v3.0.35 TodayRunStrip: auto toggle strip below earnings (monu order)
            Row(
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(palette.card).border(1.dp, palette.border, RoundedCornerShape(16.dp))
                    .padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Box(
                    modifier = Modifier.size(width = 44.dp, height = 26.dp).clip(RoundedCornerShape(13.dp))
                        .background(if (scheduleEnabled) Color(0xFF5A4BDA) else palette.border)
                        .clickable { onToggleSchedule() }.padding(3.dp),
                    contentAlignment = if (scheduleEnabled) Alignment.CenterEnd else Alignment.CenterStart
                ) { Box(Modifier.size(20.dp).clip(RoundedCornerShape(10.dp)).background(Color.White)) }
                Text("Auto · ${fmtTime12(scheduleTime)}", color = palette.text, fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                Text(if (scheduleEnabled) "Next in $countdown" else "Schedule OFF", color = palette.muted, fontSize = 12.5.sp, maxLines = 1, modifier = Modifier.weight(1f))
            }
        }

        item {
            // v3.0.35 monu Queue by type StatTiles: value / label, coloured chips
            val failedCnt = queueItems.count { it.status.contains("fail") }
            val monthTot = unlockedEarnings.sumOf { it.month }
            val goalTxt = if (monthlyGoal > 0) String.format(Locale.US, "%.0f%%", (monthTot / monthlyGoal * 100).coerceAtMost(100.0))
                else String.format(Locale.US, "$%.2f", monthTot)
            val bestDayTxt = dailyPoints.maxByOrNull { it.total() }?.label?.ifBlank { "—" } ?: "—"
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(Modifier.size(30.dp).clip(RoundedCornerShape(9.dp)).background(palette.gold), contentAlignment = Alignment.Center) {
                    Icon(Icons.Rounded.CloudUpload, contentDescription = null, tint = Color.White, modifier = Modifier.size(17.dp))
                }
                Text("Queue by type", color = palette.text, style = MaterialTheme.typography.titleMedium)
            }
            Spacer(Modifier.height(2.dp))
            val statRows = listOf(
                listOf(
                    Triple("In Queue", "$pendingCnt", "$dailyLimit / day daily batch"),
                    Triple("Submitted", "$submittedCnt", if (submittedPlatforms.isBlank()) "All time" else "All time · $submittedPlatforms")
                ),
                listOf(
                    Triple("Failed", "$failedCnt", if (failedCnt > 0) "Auto-retry queued" else "No failures"),
                    Triple("Session Alerts", "$healthBad", if (healthBad > 0) "Re-login needed" else "All sessions OK")
                ),
                listOf(
                    Triple("Monthly Goal", goalTxt, if (monthlyGoal > 0) String.format(Locale.US, "$%.2f of $%.2f", monthTot, monthlyGoal) else "Set a goal in Earnings"),
                    Triple("Best Day", bestDayTxt, "Best upload day")
                )
            )
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                statRows.forEachIndexed { rowIdx, pair ->
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        pair.forEachIndexed { colIdx, (lbl, value, sub) ->
                            val isAlert = lbl == "Session Alerts" || lbl == "Failed"
                            val chipColor = when (lbl) {
                                "In Queue" -> Color(0xFF5A4BDA); "Submitted" -> Color(0xFF0EA5E9)
                                "Failed" -> Color(0xFFF0433A); "Session Alerts" -> Color(0xFFF59E0B)
                                "Monthly Goal" -> Color(0xFF10B981); else -> Color(0xFFEC4899)
                            }
                            Row(
                                modifier = Modifier.weight(1f).clip(RoundedCornerShape(16.dp))
                                    .background(palette.card).border(1.dp, palette.text.copy(alpha = 0.09f), RoundedCornerShape(16.dp))
                                    .clickable {
                                        when (lbl) {
                                            "In Queue", "Submitted", "Failed" -> onOpenUpload()
                                            else -> onOpenEarnings()
                                        }
                                    }.padding(12.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                Box(
                                    Modifier.size(36.dp).clip(RoundedCornerShape(11.dp))
                                        .background(chipColor),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(
                                        imageVector = when (lbl) {
                                            "Failed", "Session Alerts" -> Icons.Rounded.ErrorOutline
                                            "Monthly Goal" -> Icons.Rounded.AccountBalanceWallet
                                            "In Queue" -> Icons.Rounded.Upload
                                            "Best Day" -> Icons.Rounded.GridView
                                            else -> Icons.Rounded.CheckCircleOutline
                                        },
                                        contentDescription = lbl, tint = Color.White, modifier = Modifier.size(20.dp)
                                    )
                                }
                                Column(Modifier.weight(1f)) {
                                    Text(value, color = palette.text, style = MaterialTheme.typography.headlineSmall, maxLines = 1)
                                    Text(lbl, color = palette.muted, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text(sub, color = palette.muted, fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                }
                            }
                        }
                    }
                }
            }
        }

        item {
            // v3.0.35 monu Next 7 days strip (78dp day cards) + Quick actions
            Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Column(
                    modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(26.dp))
                        .background(palette.card).border(1.dp, palette.border, RoundedCornerShape(20.dp))
                        .padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Box(Modifier.size(30.dp).clip(RoundedCornerShape(9.dp)).background(palette.gold), contentAlignment = Alignment.Center) {
                                Icon(Icons.Rounded.CalendarMonth, contentDescription = null, tint = Color.White, modifier = Modifier.size(17.dp))
                            }
                            Text("Next 7 days", color = palette.text, style = MaterialTheme.typography.titleMedium)
                        }
                        Text("See more", color = Color(0xFF5A4BDA), fontSize = 13.sp, fontWeight = FontWeight.Bold,
                            modifier = Modifier.clickable { onOpenSchedule() })
                    }
                    androidx.compose.foundation.lazy.LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        items(7) { i ->
                            val cal = Calendar.getInstance(TimeZone.getTimeZone("Asia/Dhaka"))
                            cal.add(Calendar.DAY_OF_YEAR, i)
                            val wd = java.text.SimpleDateFormat("EEE", Locale.US).apply { timeZone = TimeZone.getTimeZone("Asia/Dhaka") }.format(cal.time)
                            val dm = java.text.SimpleDateFormat("d MMM", Locale.US).apply { timeZone = TimeZone.getTimeZone("Asia/Dhaka") }.format(cal.time)
                            Column(
                                modifier = Modifier.width(78.dp).clip(RoundedCornerShape(16.dp))
                                    .background(if (i == 0) Color(0xFFF6F0FC) else palette.card)
                                    .border(1.dp, if (i == 0) Color(0xFF5A4BDA) else palette.border, RoundedCornerShape(16.dp))
                                    .padding(10.dp),
                                verticalArrangement = Arrangement.spacedBy(2.dp)
                            ) {
                                Text(if (i == 0) "Today" else wd, color = palette.text, fontSize = 13.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                                Text(dm, color = palette.muted, fontSize = 12.sp, maxLines = 1)
                                Text("Auto ${fmtTime12(scheduleTime)}", color = Color(0xFF5A4BDA), fontSize = 11.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                            }
                        }
                    }
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceAround) {
                    listOf(
                        Triple("📌", "Queue", onOpenUpload),
                        Triple("🔗", "SFTP", onOpenUpload),
                        Triple("📅", "Schedule", onOpenSchedule)
                    ).forEach { (emoji, lbl, act) ->
                        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp),
                            modifier = Modifier.clickable { act() }) {
                            Box(Modifier.size(52.dp).clip(CircleShape).background(if (palette.isDark) palette.cardAlt else Color(0xFFE3DFF8)), contentAlignment = Alignment.Center) {
                                Text(emoji, fontSize = 22.sp)
                            }
                            Text(lbl, color = palette.text, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
            }
        }

        item {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(26.dp))
                    .background(palette.card)
                    .border(1.dp, palette.border, RoundedCornerShape(20.dp))
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 14.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("Platforms", color = palette.text, style = MaterialTheme.typography.titleMedium)
                    Text(
                        "Full report →", color = palette.muted, fontSize = 13.sp, fontWeight = FontWeight.Medium,
                        modifier = Modifier.clickable { onOpenEarnings() }.padding(2.dp)
                    )
                }
                platformRows.forEachIndexed { idx, (pInfo, earning, liveStatus) ->
                    val (isLive, statusTxt) = liveStatus
                    HorizontalDivider(color = palette.border)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onOpenEarnings() }
                            .padding(horizontal = 16.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(11.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .size(36.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(palette.cardAlt)
                                .border(1.dp, palette.border, RoundedCornerShape(10.dp)),
                            contentAlignment = Alignment.Center
                        ) {
                            PlatformBadgeIcon(pInfo, 22)
                        }
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                if (pInfo.id == "istock") "iStock ESP" else pInfo.name,
                                color = palette.text, fontSize = 15.sp, fontWeight = FontWeight.Medium, maxLines = 1
                            )
                            Text("${earning?.downloads ?: 0} sales", color = palette.muted, fontSize = 12.5.sp)
                        }
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                            Box(
                                Modifier.size(7.dp).clip(RoundedCornerShape(4.dp))
                                    .background(if (isLive) Color(0xFF34D399) else palette.muted)
                            )
                            Text(statusTxt, color = palette.muted, fontSize = 13.sp)
                        }
                        Text(
                            String.format(Locale.US, "$%.2f", earning?.available ?: 0.0),
                            color = palette.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold,
                            textAlign = TextAlign.End, modifier = Modifier.width(64.dp)
                        )
                    }
                }
            }
        }

        item {
            val monthTotal = unlockedEarnings.sumOf { it.month }
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(26.dp))
                    .background(palette.card)
                    .border(1.dp, palette.border, RoundedCornerShape(20.dp))
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Text("🎯 Monthly Goal · 🔔 Alerts · 🩺 Health", color = palette.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                Text(
                    if (monthlyGoal > 0) String.format(Locale.US, "$%.2f / $%.2f · %.0f%%", monthTotal, monthlyGoal, (monthTotal / monthlyGoal * 100).coerceAtMost(100.0))
                    else String.format(Locale.US, "$%.2f this month · set a goal in the panel", monthTotal),
                    color = palette.muted, fontSize = 13.sp
                )
                Text(
                    (if (alertsUnread > 0) "$alertsUnread new alert(s)" else "No new alerts") +
                        " · " + (if (healthBad > 0) "$healthBad session(s) need re-login" else "Sessions OK (last bot check)"),
                    color = if (healthBad > 0) Color(0xFFEF4444) else palette.muted, fontSize = 13.sp
                )
            }
        }

        item {
            // v3.0.28 Daily Voice Summary (Bangla TTS, real data only)
            val ctx = LocalContext.current
            val voiceText = remember(siteEarnings, recentSales, dailyPoints, queueItems, monthlyGoal, healthBad) {
                val fmt = java.text.SimpleDateFormat("yyyy-MM-dd", Locale.US)
                fmt.timeZone = TimeZone.getTimeZone("Asia/Dhaka")
                val cal = Calendar.getInstance(TimeZone.getTimeZone("Asia/Dhaka"))
                val todayKey = fmt.format(cal.time)
                cal.add(Calendar.DAY_OF_YEAR, -1)
                val yestKey = fmt.format(cal.time)
                fun dayStats(key: String): Pair<Int, Double> {
                    val rows = recentSales.filter { it.date.take(10) == key }
                    val point = dailyPoints.firstOrNull { it.date.take(10) == key }
                    val amount = point?.total() ?: rows.sumOf { it.amount }
                    return rows.size to amount
                }
                val (tc, ta) = dayStats(todayKey)
                val (yc, ya) = dayStats(yestKey)
                buildVoiceSummaryBn(
                    hasEarnings = unlockedEarnings.any { it.synced } || recentSales.isNotEmpty(),
                    todayCount = tc, todayAmount = ta,
                    yesterdayCount = yc, yesterdayAmount = ya,
                    monthTotal = unlockedEarnings.sumOf { it.month },
                    goal = monthlyGoal,
                    queuePending = pendingCnt,
                    healthWarnings = if (healthBad > 0) listOf("${bnDigits(healthBad)}টি সাইট") else emptyList(),
                    payoutReady = unlockedEarnings
                        .filter { it.available >= it.threshold && it.available > 0 }
                        .map { it.name }
                )
            }
            var speaking by remember { mutableStateOf(false) }
            var tts by remember { mutableStateOf<TextToSpeech?>(null) }
            DisposableEffect(Unit) {
                onDispose { try { tts?.stop(); tts?.shutdown() } catch (_: Exception) {} }
            }
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(26.dp))
                    .background(palette.card)
                    .border(1.dp, palette.border, RoundedCornerShape(20.dp))
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text("🔊 আজকের সারাংশ", color = palette.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                Text(voiceText, color = palette.muted, fontSize = 13.5.sp, lineHeight = 20.sp)
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(11.dp))
                        .background(palette.cardAlt)
                        .border(1.dp, palette.border, RoundedCornerShape(11.dp))
                        .clickable {
                            if (speaking) {
                                try { tts?.stop() } catch (_: Exception) {}
                                speaking = false
                            } else {
                                val speakNow: (TextToSpeech) -> Unit = { engine ->
                                    val bnBd = Locale("bn", "BD")
                                    val res = engine.setLanguage(bnBd)
                                    if (res == TextToSpeech.LANG_MISSING_DATA ||
                                        res == TextToSpeech.LANG_NOT_SUPPORTED) {
                                        engine.setLanguage(Locale("bn", "IN"))
                                    }
                                    engine.setSpeechRate(0.95f)
                                    engine.setOnUtteranceProgressListener(
                                        object : android.speech.tts.UtteranceProgressListener() {
                                            override fun onStart(id: String?) { speaking = true }
                                            override fun onDone(id: String?) { speaking = false }
                                            @Deprecated("deprecated")
                                            override fun onError(id: String?) { speaking = false }
                                            override fun onError(id: String?, code: Int) { speaking = false }
                                        }
                                    )
                                    speaking = true
                                    engine.speak(voiceText, TextToSpeech.QUEUE_FLUSH, null, "voice-summary")
                                }
                                val existing = tts
                                if (existing != null) speakNow(existing)
                                else {
                                    lateinit var engine: TextToSpeech
                                    engine = TextToSpeech(ctx.applicationContext) { status ->
                                        if (status == TextToSpeech.SUCCESS) speakNow(engine)
                                        else speaking = false
                                    }
                                    tts = engine
                                }
                            }
                        }
                        .padding(horizontal = 16.dp, vertical = 10.dp)
                ) {
                    Text(
                        if (speaking) "⏹ থামাও" else "🔊 আজকের সারাংশ শোনো",
                        color = palette.text, fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold
                    )
                }
            }
        }

        item {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(26.dp))
                    .background(palette.card)
                    .border(1.dp, palette.border, RoundedCornerShape(20.dp))
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(14.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("Recent runs", color = palette.text, style = MaterialTheme.typography.titleMedium)
                    Text(
                        "Live log", color = palette.muted, fontSize = 13.sp, fontWeight = FontWeight.Medium,
                        modifier = Modifier.clickable { onOpenControl() }.padding(2.dp)
                    )
                }
                if (ghRuns.isEmpty()) {
                    HorizontalDivider(color = palette.border)
                    HubEmptyState(
                        "Connect GitHub in GitHub Control to see live runs.",
                        palette = palette,
                        modifier = Modifier.padding(14.dp)
                    )
                } else {
                    ghRuns.take(5).forEach { run ->
                        val st = (run.conclusion.ifBlank { run.status }).lowercase()
                        val dotColor = when {
                            st == "success" -> Color(0xFF34D399)
                            st in setOf("failure", "cancelled", "timed_out") -> palette.red
                            run.status in setOf("in_progress", "queued") -> Color(0xFFE0A458)
                            else -> palette.muted
                        }
                        HorizontalDivider(color = palette.border)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { onOpenControl() }
                                .padding(horizontal = 14.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Box(Modifier.size(7.dp).clip(RoundedCornerShape(4.dp)).background(dotColor))
                            Text(
                                run.name, color = palette.text, fontSize = 13.5.sp, maxLines = 1,
                                overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f)
                            )
                            Text(fmtRunTimeDhaka(run.createdAt), color = palette.muted, fontSize = 12.5.sp)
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
    monthlyGoal: Double = 0.0,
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
        contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        if (filterSite == "all") {
            item {
                Column {
                    Text("ALL PLATFORMS · EARNINGS", color = palette.muted, fontSize = 11.sp, fontWeight = FontWeight.Medium, letterSpacing = 1.2.sp)
                    Spacer(Modifier.height(6.dp))
                    Text("Stock Revenue Analytics", color = palette.text, fontSize = 28.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }
        item {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                HubPill("All Platforms", filterSite == "all", palette, onClick = { filterSite = "all" })
                siteEarnings.forEach { se ->
                    HubPill(se.name, filterSite == se.id, palette, onClick = { filterSite = se.id })
                }
            }
        }
        // "All" keeps the combined generic report exactly as before. Picking one
        // site swaps the KPI rows + stacked chart for that site's original-style
        // report; the detailed sections below stay and remain site-filtered.
        val selectedSite = if (filterSite == "all") null else filteredSites.firstOrNull()
        if (selectedSite != null) {
            item {
                SiteOriginalReport(
                    palette = palette,
                    site = selectedSite,
                    dailyPoints = dailyPoints,
                    recentSales = filteredSales,
                    portfolioTotals = filteredPortfolioTotals
                )
            }
        } else {
            // v3.0.57 Panel-Matched Monthly Report & Monthly Goal (All Platforms tab only)
            item {
                val chipBg = if (palette.isDark) Color(0xFF2A2840) else Color(0xFFE3DFF8)
                val goalPct = if (monthlyGoal > 0) ((totalMonth / monthlyGoal) * 100.0).coerceIn(0.0, 100.0) else 0.0
                val goalRem = if (monthlyGoal > 0) (monthlyGoal - totalMonth).coerceAtLeast(0.0) else 0.0
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    // Monthly Report Card
                    Column(
                        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp))
                            .background(palette.card).border(1.dp, palette.border, RoundedCornerShape(22.dp))
                            .padding(18.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Box(Modifier.size(34.dp).clip(RoundedCornerShape(11.dp)).background(chipBg), contentAlignment = Alignment.Center) {
                                Icon(Icons.Rounded.CalendarMonth, contentDescription = null, tint = palette.gold, modifier = Modifier.size(18.dp))
                            }
                            Text("Monthly Report", color = palette.text, fontSize = 15.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                            Box(Modifier.clip(RoundedCornerShape(99.dp)).background(chipBg).padding(horizontal = 10.dp, vertical = 4.dp)) {
                                Text("This Month", color = palette.gold, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(String.format(Locale.US, "$%.2f", totalMonth), color = palette.text, fontSize = 26.sp, fontWeight = FontWeight.ExtraBold)
                            Text("this month", color = palette.muted, fontSize = 12.5.sp, modifier = Modifier.padding(bottom = 3.dp))
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Box(Modifier.clip(RoundedCornerShape(99.dp)).background(chipBg).padding(horizontal = 10.dp, vertical = 4.dp)) {
                                Text(String.format(Locale.US, "Payable: $%.2f", totalAvail), color = palette.text, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold)
                            }
                            Box(Modifier.clip(RoundedCornerShape(99.dp)).background(chipBg).padding(horizontal = 10.dp, vertical = 4.dp)) {
                                Text("$totalDl tracked sales", color = palette.muted, fontSize = 11.5.sp, fontWeight = FontWeight.Medium)
                            }
                        }
                    }
                    // Monthly Goal Card
                    Column(
                        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp))
                            .background(palette.card).border(1.dp, palette.border, RoundedCornerShape(22.dp))
                            .padding(18.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Box(Modifier.size(34.dp).clip(RoundedCornerShape(11.dp)).background(chipBg), contentAlignment = Alignment.Center) {
                                Icon(Icons.Rounded.TrackChanges, contentDescription = null, tint = palette.gold, modifier = Modifier.size(18.dp))
                            }
                            Text("Monthly Goal", color = palette.text, fontSize = 15.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                            Box(Modifier.clip(RoundedCornerShape(99.dp)).background(chipBg).padding(horizontal = 10.dp, vertical = 4.dp)) {
                                Text(
                                    if (monthlyGoal > 0) String.format(Locale.US, "%.0f%%", goalPct) else "Unset",
                                    color = if (monthlyGoal > 0) palette.gold else palette.muted,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            }
                        }
                        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(String.format(Locale.US, "$%.2f", totalMonth), color = palette.text, fontSize = 26.sp, fontWeight = FontWeight.ExtraBold)
                            Text(
                                if (monthlyGoal > 0) String.format(Locale.US, "/ $%.2f", monthlyGoal) else "this month",
                                color = palette.muted,
                                fontSize = 12.5.sp,
                                modifier = Modifier.padding(bottom = 3.dp)
                            )
                        }
                        if (monthlyGoal > 0) {
                            LinearProgressIndicator(
                                progress = { (goalPct / 100.0).toFloat() },
                                modifier = Modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(99.dp)),
                                color = palette.gold,
                                trackColor = chipBg
                            )
                            Text(
                                if (goalRem > 0) String.format(Locale.US, "$%.2f remaining to reach goal", goalRem) else "Goal reached!",
                                color = palette.muted,
                                fontSize = 12.sp
                            )
                        } else {
                            Text("Set a monthly goal in the Web/Desktop panel to track progress.", color = palette.muted, fontSize = 12.sp)
                        }
                    }
                }
            }
            item {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    KpiMiniCard("Payable Balance", String.format(Locale.US, "$%.2f", totalAvail), Icons.Rounded.AttachMoney, palette, Modifier.weight(1f), sub = String.format(Locale.US, "$%.2f lifetime", totalAll))
                    KpiMiniCard("This Month", String.format(Locale.US, "$%.2f", totalMonth), Icons.Rounded.TrendingUp, palette, Modifier.weight(1f), sub = if (totalAll > 0) String.format(Locale.US, "%.1f%% of total revenue", totalMonth / totalAll * 100) else "Current month earnings")
                }
            }
            item {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    KpiMiniCard("Total Revenue", String.format(Locale.US, "$%.2f", totalAll), Icons.Rounded.BarChart, palette, Modifier.weight(1f), sub = "Lifetime tracked")
                    KpiMiniCard("Downloads & Sales", "$totalDl", Icons.Rounded.Download, palette, Modifier.weight(1f), sub = "All platforms")
                }
            }
            item {
                HubCard(palette = palette) {
                    HubSectionHeader("Daily Overview", badge = "Best day " + String.format(Locale.US, "$%.2f", dailyPoints.maxOfOrNull { it.total() } ?: 0.0), palette = palette)
                    DailyStackedBarChart(dailyPoints, palette, filterSite = filterSite)
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("Payout Threshold Progress", badge = "Min Cashout", palette = palette)
                filteredSites.forEach { se ->
                    val frac = (se.available / se.threshold).toFloat().coerceIn(0f, 1f)
                    val pInfo = AppCatalog.platforms.firstOrNull { it.id == se.id }
                    Column(modifier = Modifier.padding(vertical = 8.dp)) {
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.weight(1f)) {
                                if (pInfo != null) PlatformBadgeIcon(pInfo, 36)
                                Column {
                                    Text(se.name, color = palette.text, fontWeight = FontWeight.Medium, fontSize = 14.5.sp)
                                    Text(
                                        if (se.available >= se.threshold) "Ready for payout · Threshold " + String.format(Locale.US, "$%.0f", se.threshold)
                                        else String.format(Locale.US, "$%.2f remaining · Threshold $%.0f", se.threshold - se.available, se.threshold),
                                        color = palette.muted, fontSize = 12.sp
                                    )
                                }
                            }
                            Text(String.format(Locale.US, "$%.2f / $%.0f · %d%%", se.available, se.threshold, (frac * 100).toInt()), color = palette.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                        }
                        Spacer(Modifier.height(10.dp))
                        LinearProgressIndicator(
                            progress = { frac },
                            modifier = Modifier.fillMaxWidth().height(4.dp).clip(RoundedCornerShape(99.dp)),
                            color = palette.gold,
                            trackColor = palette.border
                        )
                    }
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("Split by Platform", badge = "Revenue Share", palette = palette)
                val grand = filteredSites.sumOf { maxOf(it.total, it.available) }.coerceAtLeast(0.01)
                filteredSites.forEach { se ->
                    val eff = maxOf(se.total, se.available)
                    val pct = ((eff / grand) * 100.0).toInt()
                    val pInfo = AppCatalog.platforms.firstOrNull { it.id == se.id }
                    Column(modifier = Modifier.padding(vertical = 8.dp)) {
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.weight(1f)) {
                                if (pInfo != null) PlatformBadgeIcon(pInfo, 36)
                                Column {
                                    Text(se.name, color = palette.text, fontSize = 14.5.sp, fontWeight = FontWeight.Medium)
                                    Text(String.format(Locale.US, "Available $%.2f · %d sales", se.available, se.downloads), color = palette.muted, fontSize = 12.sp)
                                }
                            }
                            Text(String.format(Locale.US, "$%.2f  %d%%", eff, pct), color = palette.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                        }
                        Spacer(Modifier.height(10.dp))
                        LinearProgressIndicator(progress = { (pct / 100f).coerceIn(0f, 1f) }, modifier = Modifier.fillMaxWidth().height(4.dp).clip(RoundedCornerShape(99.dp)), color = palette.gold, trackColor = palette.border)
                    }
                }
            }
        }
        if (filteredContentSplits.isNotEmpty()) {
        }
        if (dailyPoints.isNotEmpty()) {
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("Payments History", badge = "${filteredPayouts.size} payouts", palette = palette)
                if (filteredPayouts.isEmpty()) {
                    Text("No payout history synced for this platform yet.", color = palette.muted, fontSize = 12.sp)
                } else {
                    filteredPayouts.take(10).forEach { py ->
                        Row(modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.size(7.dp).clip(CircleShape).background(palette.green))
                            Spacer(Modifier.width(12.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text("${py.platform} · ${py.date} ${py.status}".trim(), color = palette.text, fontSize = 13.5.sp, fontWeight = FontWeight.Medium)
                                if (py.method.isNotBlank()) Text(py.method, color = palette.muted, fontSize = 12.sp)
                            }
                            Text(String.format(Locale.US, "$%.2f", py.amount), color = palette.text, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                        }
                    }
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("Live Portfolio Status", badge = "Approved ${filteredPortfolioTotals.first} · Pending ${filteredPortfolioTotals.second} · Rejected ${filteredPortfolioTotals.third}", palette = palette)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("all" to "All", "approved" to "Approved", "pending" to "Pending", "rejected" to "Rejected").forEach { (id, lbl) ->
                        HubPill(lbl, portfolioFilter == id, palette) { portfolioFilter = id }
                    }
                }
                Spacer(Modifier.height(8.dp))
                val visPort = filteredPortfolioItems.filter { portfolioFilter == "all" || it.status == portfolioFilter }
                if (visPort.isEmpty()) {
                    Text("No portfolio items in this filter.", color = palette.muted, fontSize = 12.sp)
                } else {
                    visPort.take(15).forEach { pi ->
                        Column(modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
                            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                                Text(pi.title, color = palette.text, fontSize = 13.5.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                                Spacer(Modifier.width(12.dp))
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                                    Box(Modifier.size(7.dp).clip(CircleShape).background(when (pi.status.lowercase()) { "approved" -> palette.green; "rejected" -> palette.red; else -> Color(0xFFE0A458) }))
                                    Text(pi.status.replaceFirstChar { it.uppercase() }, color = palette.muted, fontSize = 12.5.sp)
                                }
                            }
                            Text("${pi.platform} · ${pi.mediaType}${if (pi.reason.isNotBlank()) " · ${pi.reason}" else ""}", color = palette.muted, fontSize = 12.sp, maxLines = 2)
                        }
                    }
                }
            }
        }
        if (filteredBestSellers.isNotEmpty()) {
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("Live Recent Sales", badge = "${filteredSales.size} items", palette = palette)
                if (filteredSales.isEmpty()) {
                    Text("No sales yet — earnings update automatically when the bot runs.", color = palette.muted, fontSize = 12.sp)
                } else {
                    filteredSales.take(20).forEach { s ->
                        Row(modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(s.title, color = palette.text, fontSize = 13.5.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text("${s.platform} · ${s.date}${if (s.count > 1) " · ×${s.count} sales" else ""}", color = palette.muted, fontSize = 12.sp)
                            }
                            Spacer(Modifier.width(12.dp))
                            Text(String.format(Locale.US, "$%.2f", s.amount), color = palette.text, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                        }
                    }
                }
            }
        }
    }
}

// ── Per-site original-style earnings reports ─────────────────────────────────
// Shown when one site is picked in EarningsTab ("All" keeps the combined
// report). Layouts are inspired by each site's own contributor earnings page
// (see EARNINGS_DESIGN_NOTES.md); surfaces use explicit light/dark colours so
// text contrast holds in both app modes. Data comes only from the existing
// SiteEarning / DailyPoint / SaleItem model fields — nothing is invented
// (no level, royalty %, or page views, which the collector does not have).

private fun fmtUsd(v: Double): String = String.format(Locale.US, "$%.2f", v)

private fun siteDailyValues(dailyPoints: List<DailyPoint>, siteId: String): List<Pair<String, Double>> =
    dailyPoints.takeLast(14).map { pt ->
        val v = when (siteId) {
            "adobe" -> pt.adobe
            "shutterstock" -> pt.shutterstock
            "pond5" -> pt.pond5
            "freepik" -> pt.freepik
            "vecteezy" -> pt.vecteezy
            "istock" -> pt.istock
            else -> pt.total()
        }
        pt.label.ifBlank { pt.date } to v
    }

@Composable
fun SiteOriginalReport(
    palette: HubPalette,
    site: SiteEarning,
    dailyPoints: List<DailyPoint>,
    recentSales: List<SaleItem>,
    portfolioTotals: Triple<Int, Int, Int>
) {
    val daily = remember(dailyPoints, site.id) { siteDailyValues(dailyPoints, site.id) }
    when (site.id) {
        "adobe" -> AdobeEarningsReport(palette, site, daily)
        "pond5" -> Pond5EarningsReport(palette, site, daily, portfolioTotals)
        "freepik" -> FreepikEarningsReport(palette, site, daily)
        "vecteezy" -> VecteezyEarningsReport(palette, site, daily)
        "istock" -> IstockEarningsReport(palette, site, daily, recentSales)
        else -> ShutterstockEarningsReport(palette, site, daily, recentSales)
    }
}

@Composable
private fun ReportSurface(bg: Color, borderColor: Color, content: @Composable ColumnScope.() -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(26.dp))
            .background(bg)
            .border(1.dp, borderColor, RoundedCornerShape(26.dp)),
        content = content
    )
}

@Composable
private fun ReportInnerCard(
    bg: Color,
    borderColor: Color,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(bg)
            .border(1.dp, borderColor, RoundedCornerShape(18.dp))
            .padding(16.dp),
        content = content
    )
}

@Composable
private fun ReportHeader(site: SiteEarning, bg: Color, titleColor: Color, subColor: Color, subtitle: String) {
    Row(
        modifier = Modifier.fillMaxWidth().background(bg).padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        AppCatalog.platforms.firstOrNull { it.id == site.id }?.let { PlatformBadgeIcon(it, 30) }
        Column(modifier = Modifier.weight(1f)) {
            Text(site.name, color = titleColor, fontSize = 17.sp, fontWeight = FontWeight.Bold, maxLines = 1)
            Text(subtitle, color = subColor, fontSize = 11.sp, maxLines = 1)
        }
        Text(
            if (site.synced) "● Live" else "○ Not synced",
            color = subColor, fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, maxLines = 1
        )
    }
}

@Composable
private fun ReportNotSyncedNote(color: Color) {
    Text("No data for this site yet — earnings update automatically when the bot runs.", color = color, fontSize = 11.5.sp)
}

@Composable
private fun ReportStatCell(
    label: String,
    value: String,
    caption: String?,
    labelColor: Color,
    valueColor: Color,
    modifier: Modifier = Modifier,
    centered: Boolean = false,
    valueSize: Int = 20
) {
    val align = if (centered) TextAlign.Center else TextAlign.Start
    Column(
        modifier = modifier,
        horizontalAlignment = if (centered) Alignment.CenterHorizontally else Alignment.Start
    ) {
        Text(label, color = labelColor, fontSize = 10.sp, fontWeight = FontWeight.Bold, textAlign = align, maxLines = 1)
        Spacer(Modifier.height(3.dp))
        Text(value, color = valueColor, fontSize = valueSize.sp, fontWeight = FontWeight.Bold, textAlign = align, maxLines = 1)
        if (caption != null) {
            Text(caption, color = labelColor, fontSize = 10.sp, textAlign = align, maxLines = 1)
        }
    }
}

@Composable
private fun ReportRow(label: String, value: String, labelColor: Color, valueColor: Color, dividerColor: Color) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 7.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(label, color = labelColor, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
        Text(value, color = valueColor, fontSize = 12.5.sp, fontWeight = FontWeight.Bold, maxLines = 1)
    }
    Box(Modifier.fillMaxWidth().height(1.dp).background(dividerColor))
}

@Composable
private fun ReportProgress(site: SiteEarning, barColor: Color, trackColor: Color, labelColor: Color, valueColor: Color) {
    val frac = if (site.threshold > 0.0) (site.available / site.threshold).toFloat().coerceIn(0f, 1f) else 0f
    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
        Text("Payout minimum", color = labelColor, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
        Text("${fmtUsd(site.available)} of ${fmtUsd(site.threshold)}", color = valueColor, fontSize = 11.5.sp, fontWeight = FontWeight.Bold, maxLines = 1)
    }
    Spacer(Modifier.height(5.dp))
    LinearProgressIndicator(
        progress = { frac },
        modifier = Modifier.fillMaxWidth().height(7.dp).clip(RoundedCornerShape(4.dp)),
        color = barColor,
        trackColor = trackColor
    )
}

@Composable
private fun SiteReportChart(
    values: List<Pair<String, Double>>,
    barColor: Color,
    gridColor: Color,
    labelColor: Color,
    lineColor: Color? = null,
    areaColor: Color? = null,
    showBars: Boolean = true,
    showLabels: Boolean = true,
    heightDp: Int = 120
) {
    if (values.isEmpty()) return
    val maxVal = (values.maxOfOrNull { it.second } ?: 1.0).coerceAtLeast(0.5)
    Column {
        ComposeCanvas(modifier = Modifier.fillMaxWidth().height(heightDp.dp)) {
            val chartH = size.height - 10f
            for (i in 0..3) {
                val y = chartH - (chartH * i / 3f)
                drawLine(gridColor, Offset(0f, y), Offset(size.width, y), strokeWidth = 1f)
            }
            val slotW = size.width / values.size
            val barW = (slotW * 0.56f).coerceAtLeast(6f)
            val points = values.mapIndexed { idx, pair ->
                val x = idx * slotW + slotW / 2f
                val y = chartH - ((pair.second / maxVal) * (chartH - 8f)).toFloat()
                Offset(x, y)
            }
            if (showBars) {
                values.forEachIndexed { idx, pair ->
                    if (pair.second > 0.0) {
                        val h = ((pair.second / maxVal) * (chartH - 8f)).toFloat().coerceAtLeast(3f)
                        drawRoundRect(
                            barColor,
                            Offset(idx * slotW + (slotW - barW) / 2f, chartH - h),
                            Size(barW, h),
                            CornerRadius(4f, 4f)
                        )
                    }
                }
            }
            if (areaColor != null && points.size > 1) {
                val path = Path().apply {
                    moveTo(points.first().x, chartH)
                    points.forEach { lineTo(it.x, it.y) }
                    lineTo(points.last().x, chartH)
                    close()
                }
                drawPath(path, areaColor)
            }
            if (lineColor != null && points.size > 1) {
                for (i in 0 until points.size - 1) {
                    drawLine(lineColor, points[i], points[i + 1], strokeWidth = 3f, cap = StrokeCap.Round)
                }
                points.forEach { drawCircle(lineColor, radius = 4f, center = it) }
            }
        }
        if (showLabels) {
            Spacer(Modifier.height(6.dp))
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                listOf(0, values.size / 2, values.size - 1).distinct().forEach { i ->
                    Text(values[i].first.take(6), color = labelColor, fontSize = 9.sp, maxLines = 1)
                }
            }
        }
    }
}

// Adobe Stock: dark charcoal header, white surface, summary strip, blue bars.
@Composable
private fun AdobeEarningsReport(palette: HubPalette, site: SiteEarning, daily: List<Pair<String, Double>>) {
    val ink = if (palette.isDark) palette.text else Color(0xFF1D1D1F)
    val muted = if (palette.isDark) palette.muted else Color(0xFF6E6E73)
    val line = if (palette.isDark) palette.border else Color(0xFFE5E5EA)
    val blue = Color(0xFF2E6BE6)
    val magenta = Color(0xFFD6336C)
    ReportSurface(if (palette.isDark) palette.card else Color.White, palette.border) {
        ReportHeader(site, Color(0xFF1B1B1B), Color.White, Color(0xFFB8B8BE), "Contributor earnings")
        Column(modifier = Modifier.padding(16.dp)) {
            if (!site.synced) {
                ReportNotSyncedNote(muted)
                Spacer(Modifier.height(10.dp))
            }
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ReportStatCell("DOWNLOADS", "${site.downloads}", "total", muted, ink, Modifier.weight(1f))
                ReportStatCell("EARNINGS", fmtUsd(site.total), "lifetime", muted, ink, Modifier.weight(1f))
                ReportStatCell("AVAILABLE EARNINGS", fmtUsd(site.available), "payable", muted, blue, Modifier.weight(1.2f))
            }
            Spacer(Modifier.height(14.dp))
            Box(Modifier.fillMaxWidth().height(1.dp).background(line))
            Spacer(Modifier.height(14.dp))
            if (daily.isNotEmpty()) {
                Text(
                    "Daily earnings", color = ink, fontSize = 13.sp, fontWeight = FontWeight.Bold,
                    textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth()
                )
                Spacer(Modifier.height(4.dp))
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Box(Modifier.size(8.dp).clip(CircleShape).background(blue))
                    Spacer(Modifier.width(5.dp))
                    Text("Earnings", color = muted, fontSize = 10.5.sp)
                }
                Spacer(Modifier.height(8.dp))
                SiteReportChart(daily, blue, line, muted, lineColor = magenta)
                Spacer(Modifier.height(14.dp))
            }
            ReportRow("This month", fmtUsd(site.month), muted, ink, line)
            Spacer(Modifier.height(10.dp))
            ReportProgress(site, blue, line, muted, ink)
        }
    }
}

// Shutterstock: light gray surface, white cards, unpaid first, cyan bars.
@Composable
private fun ShutterstockEarningsReport(
    palette: HubPalette,
    site: SiteEarning,
    daily: List<Pair<String, Double>>,
    recentSales: List<SaleItem>
) {
    val ink = if (palette.isDark) palette.text else Color(0xFF1D1D1F)
    val muted = if (palette.isDark) palette.muted else Color(0xFF6E6E73)
    val line = if (palette.isDark) palette.border else Color(0xFFE5E5EA)
    val red = Color(0xFFEE2A24)
    val cyan = Color(0xFF00A9CE)
    ReportSurface(if (palette.isDark) palette.card else Color(0xFFF4F4F5), palette.border) {
        Box(Modifier.fillMaxWidth().height(4.dp).background(red))
        ReportHeader(site, if (palette.isDark) palette.card else Color.White, ink, muted, "Contributor earnings")
        Column(modifier = Modifier.padding(14.dp)) {
            if (!site.synced) {
                ReportNotSyncedNote(muted)
                Spacer(Modifier.height(10.dp))
            }
            ReportInnerCard(if (palette.isDark) palette.cardAlt else Color.White, line) {
                Text("Unpaid Earnings*", color = muted, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                Text(fmtUsd(site.available), color = ink, fontSize = 30.sp, fontWeight = FontWeight.Bold)
                Text("* Payable balance from the latest sync.", color = muted, fontSize = 10.5.sp)
                Spacer(Modifier.height(10.dp))
                ReportProgress(site, cyan, line, muted, ink)
            }
            Spacer(Modifier.height(12.dp))
            ReportInnerCard(if (palette.isDark) palette.cardAlt else Color.White, line) {
                Text("Latest downloads", color = ink, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                if (recentSales.isEmpty()) {
                    Spacer(Modifier.height(6.dp))
                    Text("No recent downloads synced yet.", color = muted, fontSize = 12.sp)
                } else {
                    recentSales.take(5).forEach { s ->
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(s.title, color = ink, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(s.date, color = muted, fontSize = 11.sp, maxLines = 1)
                            }
                            Text("+${fmtUsd(s.amount)}", color = ink, fontSize = 12.5.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                        }
                        Box(Modifier.fillMaxWidth().height(1.dp).background(line))
                    }
                }
            }
            if (daily.isNotEmpty()) {
                Spacer(Modifier.height(12.dp))
                ReportInnerCard(if (palette.isDark) palette.cardAlt else Color.White, line) {
                    Text("Daily earnings", color = ink, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                    Spacer(Modifier.height(8.dp))
                    SiteReportChart(daily, cyan, line, muted)
                }
            }
            Spacer(Modifier.height(12.dp))
            ReportInnerCard(if (palette.isDark) palette.cardAlt else Color.White, line) {
                Text("Earnings summary", color = ink, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                ReportRow("TOTAL EARNINGS", fmtUsd(site.total), muted, ink, line)
                ReportRow("TOTAL DOWNLOADS", "${site.downloads}", muted, ink, line)
                ReportRow("THIS MONTH", fmtUsd(site.month), muted, ink, line)
            }
        }
    }
}

// Pond5: light gray, STATISTICS heading, centered metric cards, light-blue chart.
@Composable
private fun Pond5EarningsReport(
    palette: HubPalette,
    site: SiteEarning,
    daily: List<Pair<String, Double>>,
    portfolioTotals: Triple<Int, Int, Int>
) {
    val ink = if (palette.isDark) palette.text else Color(0xFF1D1D1F)
    val muted = if (palette.isDark) palette.muted else Color(0xFF6E6E73)
    val line = if (palette.isDark) palette.border else Color(0xFFE5E5EA)
    val chartBlue = Color(0xFF4A90D9)
    ReportSurface(if (palette.isDark) palette.card else Color(0xFFF5F5F5), palette.border) {
        ReportHeader(site, if (palette.isDark) palette.card else Color(0xFFF5F5F5), ink, muted, "Artist")
        Column(modifier = Modifier.padding(16.dp)) {
            Text("STATISTICS", color = ink, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
            if (!site.synced) {
                Spacer(Modifier.height(6.dp))
                ReportNotSyncedNote(muted)
            }
            Spacer(Modifier.height(12.dp))
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                ReportInnerCard(if (palette.isDark) palette.cardAlt else Color.White, line, Modifier.weight(1f)) {
                    ReportStatCell("SALES", fmtUsd(site.total), "lifetime", muted, ink, Modifier.fillMaxWidth(), centered = true, valueSize = 18)
                }
                ReportInnerCard(if (palette.isDark) palette.cardAlt else Color.White, line, Modifier.weight(1f)) {
                    ReportStatCell("DOWNLOADS", "${site.downloads}", "total", muted, ink, Modifier.fillMaxWidth(), centered = true, valueSize = 18)
                }
            }
            Spacer(Modifier.height(10.dp))
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                ReportInnerCard(if (palette.isDark) palette.cardAlt else Color.White, line, Modifier.weight(1f)) {
                    ReportStatCell("BALANCE", fmtUsd(site.available), "payable", muted, ink, Modifier.fillMaxWidth(), centered = true, valueSize = 18)
                }
                ReportInnerCard(if (palette.isDark) palette.cardAlt else Color.White, line, Modifier.weight(1f)) {
                    ReportStatCell("THIS MONTH", fmtUsd(site.month), "earnings", muted, ink, Modifier.fillMaxWidth(), centered = true, valueSize = 18)
                }
            }
            if (daily.isNotEmpty()) {
                Spacer(Modifier.height(14.dp))
                ReportInnerCard(if (palette.isDark) palette.cardAlt else Color.White, line) {
                    Text("SALES", color = muted, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                    Spacer(Modifier.height(8.dp))
                    SiteReportChart(
                        daily, chartBlue, line, muted,
                        lineColor = chartBlue,
                        areaColor = Color(0xFFB9D6F2).copy(alpha = 0.55f),
                        showBars = false
                    )
                }
            }
            Spacer(Modifier.height(12.dp))
            ReportProgress(site, chartBlue, line, muted, ink)
            if (portfolioTotals.first + portfolioTotals.second + portfolioTotals.third > 0) {
                Spacer(Modifier.height(6.dp))
                ReportRow(
                    "Portfolio",
                    "✅ ${portfolioTotals.first} · ⏳ ${portfolioTotals.second} · ❌ ${portfolioTotals.third}",
                    muted, ink, line
                )
            }
        }
    }
}

// Freepik: navy header, white surface, Stats/Performance, yellow line, blue bars.
@Composable
private fun FreepikEarningsReport(palette: HubPalette, site: SiteEarning, daily: List<Pair<String, Double>>) {
    val ink = if (palette.isDark) palette.text else Color(0xFF1D1D1F)
    val muted = if (palette.isDark) palette.muted else Color(0xFF6E6E73)
    val line = if (palette.isDark) palette.border else Color(0xFFE5E5EA)
    val blue = Color(0xFF1273EB)
    val yellow = Color(0xFFF5B301)
    ReportSurface(if (palette.isDark) palette.card else Color.White, palette.border) {
        ReportHeader(site, Color(0xFF0D2B5C), Color.White, Color(0xFFB9CBE8), "Contributor stats")
        Column(modifier = Modifier.padding(16.dp)) {
            Text("Stats", color = ink, fontSize = 18.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.height(2.dp))
            Text("Performance", color = ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
            Text("Figures are estimates until payout is confirmed.", color = muted, fontSize = 11.5.sp)
            if (!site.synced) {
                Spacer(Modifier.height(6.dp))
                ReportNotSyncedNote(muted)
            }
            Spacer(Modifier.height(12.dp))
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                ReportInnerCard(if (palette.isDark) palette.cardAlt else Color.White, line, Modifier.weight(1f)) {
                    Text("EARNINGS", color = muted, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                    Text(fmtUsd(site.month), color = ink, fontSize = 20.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                    Text("this month", color = muted, fontSize = 10.sp)
                    if (daily.isNotEmpty()) {
                        Spacer(Modifier.height(6.dp))
                        SiteReportChart(daily, blue, line, muted, lineColor = yellow, showBars = false, showLabels = false, heightDp = 40)
                    }
                }
                ReportInnerCard(if (palette.isDark) palette.cardAlt else Color.White, line, Modifier.weight(1f)) {
                    Text("TOTAL DOWNLOADS", color = muted, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                    Text("${site.downloads}", color = ink, fontSize = 20.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                    Text("total", color = muted, fontSize = 10.sp)
                    if (daily.isNotEmpty()) {
                        Spacer(Modifier.height(6.dp))
                        SiteReportChart(daily, blue, line, muted, showLabels = false, heightDp = 40)
                        Text("daily earnings", color = muted, fontSize = 9.5.sp)
                    }
                }
            }
            if (daily.isNotEmpty()) {
                Spacer(Modifier.height(14.dp))
                Text("Daily earnings", color = ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(8.dp))
                SiteReportChart(daily, blue, line, muted)
            }
            Spacer(Modifier.height(12.dp))
            ReportRow("Available balance", fmtUsd(site.available), muted, ink, line)
            ReportRow("Total earnings", fmtUsd(site.total), muted, ink, line)
            Spacer(Modifier.height(10.dp))
            ReportProgress(site, blue, line, muted, ink)
        }
    }
}

// Vecteezy: white/orange, Estimated Payment card, tinted total boxes.
@Composable
private fun VecteezyEarningsReport(palette: HubPalette, site: SiteEarning, daily: List<Pair<String, Double>>) {
    val ink = if (palette.isDark) palette.text else Color(0xFF1D1D1F)
    val muted = if (palette.isDark) palette.muted else Color(0xFF6E6E73)
    val line = if (palette.isDark) palette.border else Color(0xFFE5E5EA)
    val orange = Color(0xFFF97316)
    val orangeDark = Color(0xFFC2410C)
    val blueTint = Color(0xFFE8F1FE)
    val blueInk = Color(0xFF1D4ED8)
    val greenTint = Color(0xFFE6F4EA)
    val greenInk = Color(0xFF137333)
    val greenBar = Color(0xFF2E9E5B)
    ReportSurface(if (palette.isDark) palette.card else Color.White, palette.border) {
        ReportHeader(site, if (palette.isDark) palette.card else Color.White, ink, muted, "Contributor earnings")
        Box(Modifier.fillMaxWidth().height(3.dp).background(orange))
        Column(modifier = Modifier.padding(16.dp)) {
            if (!site.synced) {
                ReportNotSyncedNote(muted)
                Spacer(Modifier.height(10.dp))
            }
            ReportInnerCard(if (palette.isDark) palette.cardAlt else Color(0xFFFFF3E8), if (palette.isDark) palette.border else Color(0xFFFBD9B8)) {
                Text("Estimated Payment", color = orangeDark, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                Text(fmtUsd(site.available), color = ink, fontSize = 28.sp, fontWeight = FontWeight.Bold)
                Text("Balance toward the ${fmtUsd(site.threshold)} payout minimum.", color = muted, fontSize = 11.sp)
                Spacer(Modifier.height(10.dp))
                ReportProgress(site, orange, Color(0xFFF3E2D3), muted, ink)
            }
            Spacer(Modifier.height(14.dp))
            Text("Downloads & Earnings", color = ink, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.height(10.dp))
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                ReportInnerCard(blueTint, blueTint, Modifier.weight(1f)) {
                    ReportStatCell("Total Downloads", "${site.downloads}", null, blueInk, blueInk, Modifier.fillMaxWidth(), valueSize = 20)
                }
                ReportInnerCard(greenTint, greenTint, Modifier.weight(1f)) {
                    ReportStatCell("Total Earnings", fmtUsd(site.total), null, greenInk, greenInk, Modifier.fillMaxWidth(), valueSize = 20)
                }
            }
            if (daily.isNotEmpty()) {
                Spacer(Modifier.height(14.dp))
                Text("Daily earnings", color = ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(8.dp))
                SiteReportChart(daily, greenBar, line, muted)
            }
            Spacer(Modifier.height(12.dp))
            ReportRow("This month", fmtUsd(site.month), muted, ink, line)
        }
    }
}

// iStock ESP: dark navy premium surface, royalties statement rows.
@Composable
private fun IstockEarningsReport(
    palette: HubPalette,
    site: SiteEarning,
    daily: List<Pair<String, Double>>,
    recentSales: List<SaleItem>
) {
    val ink = Color.White
    val muted = Color(0xFFB9CBE8)
    val line = if (palette.isDark) palette.border else Color(0xFFE5E5EA)
    val gold = Color(0xFFC9A227)
    val barBlue = Color(0xFF5B8DEF)
    ReportSurface(Color(0xFF0A1628), palette.border) {
        Box(Modifier.fillMaxWidth().height(3.dp).background(gold))
        ReportHeader(site, Color(0xFF0F2140), ink, muted, "ESP · Royalties")
        Column(modifier = Modifier.padding(16.dp)) {
            if (!site.synced) {
                ReportNotSyncedNote(muted)
                Spacer(Modifier.height(10.dp))
            }
            Text("Royalties balance", color = muted, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            Text(fmtUsd(site.available), color = ink, fontSize = 30.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.height(12.dp))
            ReportRow("This month royalties", fmtUsd(site.month), muted, ink, line)
            ReportRow("Total royalties", fmtUsd(site.total), muted, ink, line)
            ReportRow("Downloads", "${site.downloads}", muted, ink, line)
            Spacer(Modifier.height(12.dp))
            ReportProgress(site, gold, line, muted, ink)
            Spacer(Modifier.height(8.dp))
            Text(
                String.format(Locale.US, "$%.0f minimum · Paid on the 25th", site.threshold),
                color = gold, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold
            )
            if (daily.isNotEmpty()) {
                Spacer(Modifier.height(16.dp))
                Text("Daily royalties", color = ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(8.dp))
                SiteReportChart(daily, barBlue, line, muted)
            }
            if (recentSales.isNotEmpty()) {
                Spacer(Modifier.height(16.dp))
                Text("Recent royalties", color = ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                recentSales.take(3).forEach { s ->
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(s.title, color = ink, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(s.date, color = muted, fontSize = 11.sp, maxLines = 1)
                        }
                        Text("+${fmtUsd(s.amount)}", color = gold, fontSize = 12.5.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                    }
                    Box(Modifier.fillMaxWidth().height(1.dp).background(line))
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
    var queueGridCols by remember { mutableIntStateOf(1) }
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

    var sftpSelectedSites by remember(settings.firebaseUrl) {
        mutableStateOf(setOf("adobe", "shutterstock", "pond5", "freepik", "vecteezy", "istock"))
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
        val activeTargets = sftpSelectedSites.toList()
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
                    val wf = "main.yml"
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
            title = { Text("Delete all ${queueItems.size} queue items?", color = palette.text, fontWeight = FontWeight.SemiBold) },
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
            title = { Text("📌 Pin to Upload Date", color = palette.text, fontWeight = FontWeight.SemiBold, fontSize = 16.sp) },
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
                    Text(uploadTitleTxt, color = palette.text, fontWeight = FontWeight.SemiBold, fontSize = 16.sp)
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
        contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        item {
            HubCard(palette = palette) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("📡 Upload to SFTP & Schedule", color = palette.text, fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
                        Text("ALL 6 SITES · PUSH NOW OR SCHEDULE", color = palette.gold, fontSize = 10.sp, fontWeight = FontWeight.SemiBold)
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
                        val previewTargets = sftpSelectedSites.toList()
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
                                    .clip(RoundedCornerShape(18.dp))
                                    .background(if (goSites.isNotEmpty()) palette.goldSoft else palette.cardAlt)
                                    .border(1.dp, if (goSites.isNotEmpty()) palette.gold else palette.red, RoundedCornerShape(12.dp))
                                    .padding(horizontal = 10.dp, vertical = 5.dp)
                            )
                        }
                        Text(
                            "✕ Clear",
                            color = palette.red,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier
                                .clip(RoundedCornerShape(8.dp))
                                .background(palette.cardAlt)
                                .border(1.dp, palette.border, RoundedCornerShape(8.dp))
                                .clickable { sftpPickedUris = emptyList() }
                                .padding(horizontal = 10.dp, vertical = 4.dp)
                        )
                    }
                }
                Spacer(Modifier.height(10.dp))
                val sftpBlockedMap = getSftpMatrixBlocked()
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    val sftpPlatforms = AppCatalog.platforms
                    sftpPlatforms.forEach { p ->
                        val isLocked = p.id in sftpBlockedMap
                        val active = (p.id in sftpSelectedSites) && !isLocked
                        Row(
                            modifier = Modifier
                                .alpha(if (isLocked) 0.42f else 1f)
                                .clip(RoundedCornerShape(8.dp))
                                .background(if (active) palette.goldSoft else palette.cardAlt)
                                .border(1.dp, if (active) palette.gold else palette.border, RoundedCornerShape(8.dp))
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
                                fontWeight = if (active) FontWeight.SemiBold else FontWeight.SemiBold
                            )
                            if (isLocked) {
                                Text("🔒", fontSize = 10.sp)
                            } else if (active) {
                                Text("✓", color = palette.gold, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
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
                            .clip(RoundedCornerShape(26.dp))
                            .background(palette.cardAlt)
                            .border(1.dp, palette.border, RoundedCornerShape(20.dp))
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
                        val wf = "main.yml"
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
                Text("Queue (${queueItems.size})", color = palette.text, fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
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
                    HubPill(
                        if (queueGridCols == 1) "⊞ Grid: 1 Col" else "⊞ Grid: 2 Col",
                        queueGridCols == 2,
                        palette
                    ) {
                        queueGridCols = if (queueGridCols == 1) 2 else 1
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
        val queueRows = filteredQueue.chunked(queueGridCols.coerceAtLeast(1))
        val isCompactGrid = queueGridCols >= 2
        items(queueRows, key = { row -> row.joinToString("|") { "${it.queueNode}_${it.id}" } }) { rowItems ->
          Row(
              modifier = Modifier.fillMaxWidth(),
              horizontalArrangement = Arrangement.spacedBy(8.dp)
          ) {
            rowItems.forEach { q ->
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
                    .weight(1f)
                    .clip(RoundedCornerShape(if (isCompactGrid) 13.dp else 16.dp))
                    .background(palette.card)
                    .border(if (isPinnedOrSched) 1.5.dp else 1.dp, cardBorder, RoundedCornerShape(if (isCompactGrid) 13.dp else 16.dp))
                    .clickable { editingItem = q }
            ) {
                // 1. Top Full-Width Media Preview + Floating Status & Pin Badges (matches Web Panel)
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(if (isCompactGrid) 104.dp else 172.dp)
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
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(palette.gold)
                                    .padding(horizontal = 9.dp, vertical = 3.dp)
                            ) {
                                Text(
                                    if (q.scheduledDate.isNotBlank()) "📌 ${q.scheduledDate.take(10)}" else "📌 Pinned",
                                    color = Color(0xFF111111),
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.SemiBold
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
                        fontWeight = FontWeight.SemiBold,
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
                                fontWeight = FontWeight.SemiBold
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
                                                        .clip(RoundedCornerShape(8.dp))
                                                        .background(chipColor)
                                                )
                                                if (pLogo != null) {
                                                    PlatformBadgeIcon(pLogo, 18)
                                                } else {
                                                    Text(
                                                        text = t.take(2).uppercase(),
                                                        color = palette.text,
                                                        fontSize = 10.sp,
                                                        fontWeight = FontWeight.SemiBold
                                                    )
                                                }
                                            }
                                            Spacer(Modifier.width(5.dp))
                                            Text(
                                                text = stLabel,
                                                color = chipColor,
                                                fontSize = 10.sp,
                                                fontWeight = FontWeight.SemiBold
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
                                Text("🔄 Retry Failed", color = palette.green, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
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
                                    fontWeight = FontWeight.SemiBold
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
                            Text("✏️ Edit", color = palette.text, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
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
                            Text(if (isCompactGrid) "🗑️" else "🗑️ Delete", color = palette.red, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
            }
            }
            if (isCompactGrid && rowItems.size == 1) {
                Spacer(Modifier.weight(1f))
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
        title = { Text("Edit ${item.fileName}", fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                SeoScorePill(title, kwText.split(",").map { it.trim() }.filter { it.isNotEmpty() }, palette)
                HubInput(title, { title = it }, "Title", palette)
                HubInput(description, { description = it }, "Description", palette, minLines = 2, maxLines = 3)
                HubInput(kwText, { kwText = it }, "Keywords", palette, minLines = 3, maxLines = 5)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AppCatalog.platforms.forEach { pl ->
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
fun KpiMiniCard(label: String, value: String, icon: ImageVector, palette: HubPalette, modifier: Modifier = Modifier, sub: String = "") {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(26.dp))
            .background(palette.card)
            .border(1.dp, palette.border, RoundedCornerShape(20.dp))
            .padding(18.dp)
    ) {
        Text(label, color = palette.muted, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Spacer(Modifier.height(8.dp))
        Text(value, color = palette.text, fontSize = 27.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
        if (sub.isNotBlank()) {
            Spacer(Modifier.height(6.dp))
            Text(sub, color = palette.muted, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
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

@Volatile
private var _sharedSvgLoader: ImageLoader? = null
private fun getSharedSvgImageLoader(ctx: android.content.Context): ImageLoader {
    return _sharedSvgLoader ?: synchronized(Unit) {
        _sharedSvgLoader ?: ImageLoader.Builder(ctx.applicationContext)
            .components { add(SvgDecoder.Factory()) }
            .crossfade(true)
            .build()
            .also { _sharedSvgLoader = it }
    }
}

private fun isAudioAsset(item: QueueItem): Boolean {
    val ext = item.fileName.substringAfterLast('.', "").lowercase()
    return item.contentType.equals("AUDIO", true) ||
        ext in setOf("mp3", "wav", "ogg", "flac", "m4a", "aac")
}

@Composable
private fun ChromiumAudioPreview(
    audioUrl: String,
    modifier: Modifier = Modifier
) {
    val safeUrl = remember(audioUrl) {
        audioUrl.replace("&", "&amp;").replace("\"", "&quot;").replace("<", "&lt;").replace(">", "&gt;")
    }
    val htmlContent = remember(safeUrl) {
        """<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"></head>
<body style="margin:0;padding:12px;background:#15151D;display:flex;align-items:center;justify-content:center;height:100vh;box-sizing:border-box;">
<audio controls autoplay preload="metadata" src="$safeUrl" style="width:100%;"></audio>
</body></html>"""
    }
    val baseOrigin = remember(audioUrl) {
        runCatching { val u = URL(audioUrl); "${u.protocol}://${u.host}/" }.getOrDefault("https://localhost/")
    }
    AndroidView(
        modifier = modifier,
        factory = { context ->
            WebView(context).apply {
                setBackgroundColor(android.graphics.Color.parseColor("#15151D"))
                settings.apply {
                    javaScriptEnabled = true
                    mediaPlaybackRequiresUserGesture = false
                    mixedContentMode = WebSettings.MIXED_CONTENT_ALWAYS_ALLOW
                }
                tag = audioUrl
                loadDataWithBaseURL(baseOrigin, htmlContent, "text/html", "utf-8", null)
            }
        },
        update = { wv ->
            if (wv.tag != audioUrl) {
                wv.tag = audioUrl
                wv.stopLoading()
                wv.loadDataWithBaseURL(baseOrigin, htmlContent, "text/html", "utf-8", null)
            }
        },
        onRelease = { wv ->
            runCatching { wv.stopLoading(); wv.loadUrl("about:blank"); wv.destroy() }
        }
    )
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
                tag = "$videoUrl|$interactive"
                loadDataWithBaseURL(baseOrigin, htmlContent, "text/html", "utf-8", null)
            }
        },
        update = { wv ->
            val key = "$videoUrl|$interactive"
            if (wv.tag != key) {
                wv.tag = key
                wv.stopLoading()
                wv.loadDataWithBaseURL(baseOrigin, htmlContent, "text/html", "utf-8", null)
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
    var thumbError by remember(item.id, directImgUrl) { mutableStateOf(false) }
    var renderedFrame by remember(item.fileUrl) { mutableStateOf(videoThumbCache[item.fileUrl]) }
    var webVidReady by remember(item.fileUrl) { mutableStateOf(false) }

    val mediaImageLoader = remember(ctx) { getSharedSvgImageLoader(ctx) }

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
            directImgUrl.isNotBlank() && !thumbError -> {
                AsyncImage(
                    model = ImageRequest.Builder(ctx)
                        .data(directImgUrl)
                        .addHeader("User-Agent", "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36")
                        .crossfade(true)
                        .build(),
                    imageLoader = mediaImageLoader,
                    contentDescription = item.fileName,
                    contentScale = if (isVec) ContentScale.Fit else ContentScale.Crop,
                    onError = { thumbError = true },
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
                    fontWeight = FontWeight.SemiBold,
                    fontSize = 14.sp
                )
            }
        }
        if (isVid) {
            val hasThumb = webVidReady || renderedFrame != null || directImgUrl.isNotBlank()
            Box(
                modifier = Modifier
                    .size(46.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(Color.Black.copy(alpha = if (hasThumb) 0.50f else 0.70f))
                    .border(1.5.dp, Color.White.copy(alpha = 0.85f), RoundedCornerShape(8.dp)),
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
@OptIn(ExperimentalLayoutApi::class)
private fun MediaPreviewDialog(
    item: QueueItem,
    palette: HubPalette,
    onDismiss: () -> Unit
) {
    val ctx = LocalContext.current
    val isVid = isVideoAsset(item)
    val isAud = isAudioAsset(item)
    val isVec = isVectorAsset(item)
    val isAiVec = isAiOrPdfVector(item)
    val previewImg = item.thumbUrl.ifBlank { item.previewUrl.ifBlank { if (isImageAsset(item)) item.fileUrl else "" } }
    var dialogImgError by remember(item.id) { mutableStateOf(false) }
    var cachedAiBmp by remember(item.fileUrl) { mutableStateOf(videoThumbCache[item.fileUrl]) }
    val dialogImageLoader = remember(ctx) { getSharedSvgImageLoader(ctx) }
    LaunchedEffect(item.fileUrl, isAiVec, previewImg) {
        if (isAiVec && previewImg.isBlank() && item.fileUrl.isNotBlank() && cachedAiBmp == null) {
            val bmp = withContext(Dispatchers.IO) { renderPdfVectorThumb(ctx, item.fileUrl) }
            if (bmp != null) {
                videoThumbCache[item.fileUrl] = bmp
                cachedAiBmp = bmp
            }
        }
    }
    val purple = Color(0xFF5A4BDA)
    val brand = mapOf(
        "adobe" to Color(0xFFED1C24), "shutterstock" to Color(0xFFEE2E24),
        "pond5" to Color(0xFF00A99D), "freepik" to Color(0xFF1273EB),
        "vecteezy" to Color(0xFFFF7A00), "istock" to Color(0xFF0B3D91)
    )
    val stLower = item.status.lowercase()
    val stColor = when {
        stLower.contains("fail") || stLower.contains("reject") || stLower.contains("error") -> Color(0xFFC62828)
        stLower.contains("done") || stLower.contains("submit") || stLower.contains("upload") || stLower.contains("live") -> Color(0xFF14804A)
        else -> purple
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = palette.card,
        shape = RoundedCornerShape(24.dp),
        title = {
            Text(
                item.title.ifBlank { item.fileName },
                color = palette.text,
                fontWeight = FontWeight.ExtraBold,
                fontSize = 16.sp,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
        },
        text = {
            Column(
                modifier = Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                if (isVid && item.fileUrl.isNotBlank()) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(220.dp)
                            .clip(RoundedCornerShape(18.dp))
                            .background(Color.Black),
                        contentAlignment = Alignment.Center
                    ) {
                        ChromiumVideoPreview(
                            videoUrl = item.fileUrl,
                            interactive = true,
                            modifier = Modifier.fillMaxSize()
                        )
                    }
                } else if (isAud && item.fileUrl.isNotBlank()) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(92.dp)
                            .clip(RoundedCornerShape(18.dp))
                            .background(Color(0xFF15151D)),
                        contentAlignment = Alignment.Center
                    ) {
                        ChromiumAudioPreview(
                            audioUrl = item.fileUrl,
                            modifier = Modifier.fillMaxSize()
                        )
                    }
                } else if (previewImg.isNotBlank() && !dialogImgError) {
                    AsyncImage(
                        model = ImageRequest.Builder(ctx)
                            .data(previewImg)
                            .addHeader("User-Agent", "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36")
                            .crossfade(true)
                            .build(),
                        imageLoader = dialogImageLoader,
                        contentDescription = item.fileName,
                        contentScale = ContentScale.Fit,
                        onError = { dialogImgError = true },
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(240.dp)
                            .clip(RoundedCornerShape(18.dp))
                            .background(if (isVec && !palette.isDark) Color(0xFFE3DFF8) else palette.cardAlt)
                    )
                } else if (cachedAiBmp != null) {
                    Image(
                        bitmap = cachedAiBmp!!.asImageBitmap(),
                        contentDescription = item.fileName,
                        contentScale = ContentScale.Fit,
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(240.dp)
                            .clip(RoundedCornerShape(18.dp))
                            .background(if (palette.isDark) palette.cardAlt else Color(0xFFE3DFF8))
                    )
                } else {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(18.dp))
                            .background(palette.cardAlt)
                            .padding(vertical = 30.dp, horizontal = 18.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Text("🖼️", fontSize = 30.sp)
                        Text(
                            if (dialogImgError) "Preview load hoyni" else "No visual preview",
                            color = palette.text, fontWeight = FontWeight.Bold, fontSize = 14.sp
                        )
                        Text(
                            if (dialogImgError) "Link broken / expired hote pare." else "Ei file-er preview dekha jay na.",
                            color = palette.muted, fontSize = 12.sp, textAlign = TextAlign.Center
                        )
                    }
                }
                // status pill + type
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(stColor.copy(alpha = 0.12f))
                            .padding(horizontal = 11.dp, vertical = 5.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Box(Modifier.size(7.dp).clip(CircleShape).background(stColor))
                        Text(item.status, color = stColor, fontWeight = FontWeight.ExtraBold, fontSize = 11.5.sp)
                    }
                    Text(
                        "${item.fileFormat.ifBlank { item.contentType }} · ${formatBytesLabel(item.fileSize)}".trim(' ', '·'),
                        color = palette.muted, fontWeight = FontWeight.Bold, fontSize = 11.5.sp
                    )
                }
                // file info row
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(18.dp))
                        .background(palette.cardAlt)
                        .padding(horizontal = 12.dp, vertical = 9.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(9.dp)
                ) {
                    Text("📄", fontSize = 15.sp)
                    Text(item.fileName, color = palette.text, fontWeight = FontWeight.SemiBold, fontSize = 13.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
                if (item.targets.isNotEmpty()) {
                    Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
                        Text("PLATFORMS", color = palette.muted, fontWeight = FontWeight.ExtraBold, fontSize = 11.sp)
                        FlowRow(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
                            item.targets.forEach { t ->
                                Row(
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(999.dp))
                                        .border(1.dp, palette.border, RoundedCornerShape(999.dp))
                                        .padding(horizontal = 12.dp, vertical = 6.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(7.dp)
                                ) {
                                    Box(Modifier.size(9.dp).clip(CircleShape).background(brand[t.lowercase()] ?: purple))
                                    Text(t.replaceFirstChar { it.uppercase() }, color = palette.text, fontWeight = FontWeight.Bold, fontSize = 12.5.sp)
                                }
                            }
                        }
                    }
                }
                if (item.description.isNotBlank()) {
                    Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
                        Text("DESCRIPTION", color = palette.muted, fontWeight = FontWeight.ExtraBold, fontSize = 11.sp)
                        Text(item.description.take(220), color = palette.muted, fontSize = 13.sp, maxLines = 4, overflow = TextOverflow.Ellipsis)
                    }
                }
                if (item.keywords.isNotEmpty()) {
                    Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
                        Text("KEYWORDS", color = palette.muted, fontWeight = FontWeight.ExtraBold, fontSize = 11.sp)
                        FlowRow(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
                            item.keywords.take(12).forEach { kw ->
                                Text(
                                    kw, color = if (palette.isDark) palette.gold else purple, fontWeight = FontWeight.SemiBold, fontSize = 12.sp,
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(999.dp))
                                        .background(if (palette.isDark) palette.cardAlt else Color(0xFFE3DFF8))
                                        .padding(horizontal = 11.dp, vertical = 5.dp)
                                )
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            if (item.fileUrl.isNotBlank()) {
                Button(
                    onClick = {
                        try { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(item.fileUrl))) } catch (_: Exception) {}
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = purple, contentColor = Color.White),
                    shape = RoundedCornerShape(14.dp)
                ) { Text("Open original ↗", fontWeight = FontWeight.ExtraBold) }
            }
        },
        dismissButton = {
            OutlinedButton(
                onClick = onDismiss,
                shape = RoundedCornerShape(14.dp),
                border = BorderStroke(1.dp, palette.border)
            ) { Text("Close", color = palette.text, fontWeight = FontWeight.Bold) }
        }
    )
}
