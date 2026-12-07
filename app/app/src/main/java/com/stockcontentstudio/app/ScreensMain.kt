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
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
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
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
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

private fun queryFileSize(ctx: android.content.Context, uri: Uri): Long {
    ctx.contentResolver.query(uri, null, null, null, null)?.use { c ->
        val idx = c.getColumnIndex(OpenableColumns.SIZE)
        if (idx >= 0 && c.moveToFirst()) return c.getLong(idx)
    }
    return 0L
}

private val EARNINGS_STOP_WORDS = setOf(
    "the", "and", "for", "with", "from", "that", "this", "your", "into", "over", "under",
    "stock", "photo", "video", "vector", "image", "sale", "adobe", "shutterstock",
    "pond5", "freepik", "vecteezy", "istock", "asset"
)

// Web CONTENT_TYPES colors (index.html) for the content-type split.
private val CONTENT_TYPE_COLORS = mapOf(
    "VIDEO" to Color(0xFF10B981),
    "PHOTO" to Color(0xFF2563EB),
    "VECTOR" to Color(0xFF7C3AED),
    "PSD" to Color(0xFF0EA5E9),
    "MOTION" to Color(0xFF8B5CF6),
    "AUDIO" to Color(0xFFF59E0B)
)

// Web site accent colours (index.html siteRows).
private val WEB_SITE_ACCENTS = mapOf(
    "adobe" to Color(0xFF2563EB),
    "shutterstock" to Color(0xFFEF4444),
    "pond5" to Color(0xFF7C3AED),
    "freepik" to Color(0xFF0EA5E9),
    "vecteezy" to Color(0xFFF59E0B),
    "istock" to Color(0xFF00875A)
)

private fun money(v: Double): String = String.format(Locale.US, "$%.2f", v)

private fun webSiteStatus(se: SiteEarning): String = when {
    se.synced -> "Live"
    se.id == "vecteezy" -> "Paused"
    se.id == "istock" -> "HAR Pending"
    else -> "Pending"
}

private data class HomeStat(
    val label: String,
    val value: String,
    val icon: ImageVector,
    val grad: List<Color>,
    val iconTint: Color,
    val toSchedule: Boolean
)

@Composable
private fun WebStatCard(stat: HomeStat, palette: HubPalette, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(18.dp))
            .background(palette.card)
            .border(1.5.dp, palette.border, RoundedCornerShape(18.dp))
            .clickable { onClick() }
            .padding(16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Box(
            modifier = Modifier.size(48.dp)
                .clip(RoundedCornerShape(14.dp))
                .background(Brush.linearGradient(stat.grad)),
            contentAlignment = Alignment.Center
        ) {
            Icon(stat.icon, contentDescription = null, tint = stat.iconTint, modifier = Modifier.size(22.dp))
        }
        Column(modifier = Modifier.weight(1f)) {
            Text(stat.label.uppercase(), color = palette.muted, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold, maxLines = 1)
            Spacer(Modifier.height(3.dp))
            Text(stat.value, color = palette.text, fontFamily = OutfitFontFamily, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
private fun WebPlatformEarnCard(se: SiteEarning, palette: HubPalette, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val pInfo = AppCatalog.platforms.firstOrNull { it.id == se.id }
    val accent = WEB_SITE_ACCENTS[se.id] ?: pInfo?.color ?: palette.gold
    val pct = ((se.available / se.threshold) * 100.0).coerceIn(0.0, 100.0).toInt()
    val status = webSiteStatus(se)
    val live = se.synced
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(20.dp))
            .background(palette.card)
            .border(1.5.dp, palette.border, RoundedCornerShape(20.dp))
            .clickable { onClick() }
    ) {
        // Web .p-earn-card::after radial glow, top-right, accent at low alpha.
        Box(
            modifier = Modifier.size(110.dp).align(Alignment.TopEnd)
                .offset(x = 40.dp, y = (-40).dp)
                .background(Brush.radialGradient(listOf(accent.copy(alpha = 0.14f), Color.Transparent)), CircleShape)
        )
        Column(modifier = Modifier.padding(18.dp)) {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Row(modifier = Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Box(
                        modifier = Modifier.size(36.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(accent.copy(alpha = 0.08f))
                            .border(1.dp, accent.copy(alpha = 0.20f), RoundedCornerShape(12.dp)),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(pInfo?.shortCode ?: se.id.take(2).uppercase(), color = accent, fontSize = 12.sp, fontWeight = FontWeight.ExtraBold)
                    }
                    Text(se.name, color = palette.text, fontSize = 13.5.sp, fontWeight = FontWeight.ExtraBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(999.dp))
                        .background(if (live) palette.green.copy(alpha = 0.14f) else palette.cardAlt)
                        .padding(horizontal = 9.dp, vertical = 3.dp)
                ) {
                    Text(if (live) "● Live" else status, color = if (live) palette.green else palette.muted, fontSize = 10.5.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                }
            }
            Spacer(Modifier.height(13.dp))
            Text(money(se.available), color = palette.text, fontFamily = OutfitFontFamily, fontSize = 27.sp, fontWeight = FontWeight.ExtraBold, maxLines = 1)
            Spacer(Modifier.height(8.dp))
            Box(
                modifier = Modifier.fillMaxWidth().height(6.dp)
                    .clip(RoundedCornerShape(999.dp))
                    .background(palette.cardAlt)
            ) {
                Box(
                    modifier = Modifier.fillMaxWidth((pct / 100f).coerceIn(0f, 1f)).fillMaxHeight()
                        .clip(RoundedCornerShape(999.dp))
                        .background(accent)
                )
            }
            Spacer(Modifier.height(10.dp))
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Text("${se.downloads} sales · ${if (live) "Synced" else status}", color = palette.muted, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text("$pct%", color = palette.muted, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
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
    onOpenSchedule: () -> Unit = {}
) {
    val totalAvail = siteEarnings.sumOf { it.available }
    val totalGross = siteEarnings.sumOf { it.total }
    val pendingCnt = queueItems.count { it.status == "pending" || it.status == "partial_failed" }
    val submittedCnt = queueItems.count { it.status == "submitted" }
    val failedCnt = queueItems.count { it.status.contains("fail") }
    val countByType = { t: String -> queueItems.count { it.contentType.uppercase() == t } }
    val templateCnt = queueItems.count { it.contentType.uppercase() == "TEMPLATE" || it.contentType.uppercase() == "PSD" }
    val schedDays = if (pendingCnt > 0) ((pendingCnt + dailyLimit - 1) / dailyLimit) else 0

    var nowMs by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) {
        while (true) {
            nowMs = System.currentTimeMillis()
            delay(1000L)
        }
    }
    val countdown = remember(scheduleTime, nowMs) { computeDhakaCountdown(scheduleTime, nowMs) }
    val dhakaTz = remember { TimeZone.getTimeZone("Asia/Dhaka") }
    val clockTime = remember(nowMs) { SimpleDateFormat("hh:mm:ss a", Locale.US).apply { timeZone = dhakaTz }.format(Date(nowMs)) }
    val clockDate = remember(nowMs) { SimpleDateFormat("EEE, MMM d", Locale.US).apply { timeZone = dhakaTz }.format(Date(nowMs)) + " · Dhaka (GMT+6)" }

    val goldGrad = listOf(Color(0xFFFFD400), Color(0xFFFFAB00))
    val greenGrad = listOf(Color(0xFF2ECC71), Color(0xFF26DE81))
    val redGrad = listOf(Color(0xFFFF7675), Color(0xFFEE5253))
    val amberGrad = listOf(Color(0xFFFFC300), Color(0xFFFF8A00))
    val lemonGrad = listOf(Color(0xFFFFE44D), Color(0xFFFFC300))
    val darkIcon = Color(0xFF211D12)
    val stats = listOf(
        HomeStat("Queued Uploads", "$pendingCnt", Icons.Rounded.Schedule, goldGrad, darkIcon, false),
        HomeStat("Submitted", "$submittedCnt", Icons.Rounded.CheckCircle, greenGrad, Color.White, false),
        HomeStat("Failed Uploads", "$failedCnt", Icons.Rounded.Warning, redGrad, Color.White, false),
        HomeStat("Daily Batch Limit", "$dailyLimit / day", Icons.Rounded.Bolt, amberGrad, darkIcon, true),
        HomeStat("Scheduled Days", "$schedDays", Icons.Rounded.CalendarMonth, lemonGrad, darkIcon, true),
        HomeStat("Vectors Loaded", "${countByType("VECTOR")}", Icons.Rounded.Brush, goldGrad, darkIcon, false),
        HomeStat("Photos Loaded", "${countByType("PHOTO")}", Icons.Rounded.Image, greenGrad, Color.White, false),
        HomeStat("Videos Loaded", "${countByType("VIDEO")}", Icons.Rounded.Movie, amberGrad, darkIcon, false),
        HomeStat("Audios Loaded", "${countByType("AUDIO")}", Icons.Rounded.MusicNote, amberGrad, darkIcon, false),
        HomeStat("Templates / PSD", "$templateCnt", Icons.Rounded.Layers, lemonGrad, darkIcon, false)
    )

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            // Web .hero-banner (dark gradient, radius 24, padding 26x28).
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(24.dp))
                    .background(Brush.linearGradient(listOf(palette.heroStart, palette.heroEnd)))
                    .border(1.dp, if (palette.isDark) Color(0xFF282828) else palette.gold.copy(alpha = 0.28f), RoundedCornerShape(24.dp))
                    .padding(20.dp)
            ) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.Top) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            "${dhakaGreeting()}, Automation Hub",
                            color = Color.White,
                            fontFamily = OutfitFontFamily,
                            fontSize = 26.sp,
                            fontWeight = FontWeight.Black,
                            lineHeight = 30.sp
                        )
                        Spacer(Modifier.height(5.dp))
                        Text(
                            "$pendingCnt pending in queue · Auto-Schedule ${if (scheduleEnabled) "ON" else "OFF"}",
                            color = Color(0xFFE8DEC3),
                            fontSize = 13.5.sp
                        )
                    }
                    Column(horizontalAlignment = Alignment.End, modifier = Modifier.padding(start = 12.dp)) {
                        Text(clockTime, color = palette.gold, fontFamily = OutfitFontFamily, fontSize = 30.sp, fontWeight = FontWeight.Black, maxLines = 1)
                        Text(clockDate, color = Color(0xFFD8CCA9), fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                    }
                }
                Spacer(Modifier.height(16.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    HubGoldButton("+ Upload Files", palette, onClick = onOpenUpload)
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(12.dp))
                            .background(palette.gold.copy(alpha = 0.12f))
                            .border(1.5.dp, palette.gold.copy(alpha = 0.42f), RoundedCornerShape(12.dp))
                            .clickable { onOpenEarnings() }
                            .padding(horizontal = 16.dp, vertical = 9.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("View Earnings", color = palette.gold, fontWeight = FontWeight.ExtraBold, fontSize = 13.sp, maxLines = 1)
                    }
                }
                Spacer(Modifier.height(12.dp))
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(if (scheduleEnabled) Color(0xFF22C55E).copy(alpha = 0.18f) else palette.gold.copy(alpha = 0.14f))
                            .border(1.dp, if (scheduleEnabled) Color(0xFF22C55E).copy(alpha = 0.55f) else palette.gold.copy(alpha = 0.35f), RoundedCornerShape(999.dp))
                            .padding(horizontal = 10.dp, vertical = 6.dp)
                    ) {
                        Text(
                            if (scheduleEnabled) "⏰ Auto: ON" else "⏸ Auto: OFF",
                            color = if (scheduleEnabled) Color(0xFF86EFAC) else palette.gold,
                            fontSize = 10.5.sp,
                            fontWeight = FontWeight.Black,
                            maxLines = 1
                        )
                    }
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(Brush.horizontalGradient(goldGrad))
                            .padding(horizontal = 10.dp, vertical = 6.dp)
                    ) {
                        Text(
                            if (scheduleEnabled) countdown else "Paused",
                            color = Color(0xFF211D12),
                            fontFamily = FontFamily.Monospace,
                            fontSize = 10.5.sp,
                            fontWeight = FontWeight.Black,
                            maxLines = 1
                        )
                    }
                    Text("$scheduleTime Dhaka · $dailyLimit/day", color = Color(0xFFE8DEC3), fontSize = 11.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                }
            }
        }

        item {
            // Web dashboard order: section head, platform cards grid, summary bar.
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                HubSectionHeader("💰 Stock Earnings", palette = palette, actionText = "Full Earnings Report ↗", onAction = onOpenEarnings)
                siteEarnings.chunked(2).forEach { row ->
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        row.forEach { se ->
                            WebPlatformEarnCard(se, palette, Modifier.weight(1f)) { onOpenEarnings() }
                        }
                        if (row.size == 1) Spacer(Modifier.weight(1f))
                    }
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .background(palette.card)
                        .border(1.5.dp, palette.border, RoundedCornerShape(16.dp))
                        .padding(horizontal = 18.dp, vertical = 13.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        buildAnnotatedString {
                            append("All platforms available balance: ")
                            withStyle(SpanStyle(fontWeight = FontWeight.ExtraBold, color = palette.text)) { append(money(totalAvail)) }
                            append(" · Total tracked revenue: ")
                            withStyle(SpanStyle(fontWeight = FontWeight.ExtraBold, color = palette.text)) { append(money(totalGross)) }
                        },
                        color = palette.muted,
                        fontSize = 13.sp,
                        modifier = Modifier.weight(1f)
                    )
                    Text(
                        "View charts & breakdown ↗",
                        color = palette.gold,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.ExtraBold,
                        modifier = Modifier.clickable { onOpenEarnings() }.padding(start = 8.dp),
                        maxLines = 1
                    )
                }
            }
        }

        item {
            // Web 5x2 Sunshine Stat Cards (2 columns on phone).
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                stats.chunked(2).forEach { row ->
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        row.forEach { st ->
                            WebStatCard(st, palette, Modifier.weight(1f)) { if (st.toSchedule) onOpenSchedule() else onOpenUpload() }
                        }
                        if (row.size == 1) Spacer(Modifier.weight(1f))
                    }
                }
            }
        }

        item {
            HubCard(palette = palette) {
                HubSectionHeader("🕘 Recently Added in Queue", palette = palette, actionText = "Open queue ↗", onAction = onOpenUpload)
                if (queueItems.isEmpty()) {
                    Text("No files uploaded in stockQueue yet. Open Upload Queue to add files.", color = palette.muted, fontSize = 13.sp)
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        queueItems.take(4).forEach { q ->
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(15.dp))
                                    .background(palette.cardAlt)
                                    .border(1.dp, palette.border, RoundedCornerShape(15.dp))
                                    .clickable { onOpenUpload() }
                                    .padding(14.dp)
                            ) {
                                Text(q.title.ifBlank { q.fileName }, color = palette.text, fontSize = 13.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Spacer(Modifier.height(4.dp))
                                Text("${q.contentType} · ${q.status}", color = palette.muted, fontSize = 12.sp)
                                if (q.targets.isNotEmpty()) {
                                    Spacer(Modifier.height(8.dp))
                                    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                        q.targets.forEach { t ->
                                            Box(
                                                modifier = Modifier
                                                    .clip(RoundedCornerShape(999.dp))
                                                    .background(palette.goldSoft)
                                                    .padding(horizontal = 8.dp, vertical = 3.dp)
                                            ) {
                                                Text(t, color = palette.gold, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                                            }
                                        }
                                    }
                                }
                            }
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
    settings: AppSettings,
    siteEarnings: List<SiteEarning>,
    recentSales: List<SaleItem>,
    dailyPoints: List<DailyPoint>,
    bestSellers: List<SaleItem>,
    payments: List<PaymentItem> = emptyList(),
    byContentType: Map<String, Pair<Double, Int>> = emptyMap(),
    portfolioBySite: Map<String, Triple<Int, Int, Int>> = emptyMap(),
    portfolioItems: List<PortfolioItem> = emptyList(),
    onNotify: (String) -> Unit = {}
) {
    var filterSite by remember { mutableStateOf("all") }
    var psFilter by remember { mutableStateOf("all") }
    var copiedBookmarklet by remember { mutableStateOf(false) }
    val clipboardManager = LocalClipboardManager.current

    val filteredSites = remember(siteEarnings, filterSite) { if (filterSite == "all") siteEarnings else siteEarnings.filter { it.id == filterSite } }
    val filteredSales = remember(recentSales, filterSite) { if (filterSite == "all") recentSales else recentSales.filter { it.platform.contains(filterSite, ignoreCase = true) } }
    val totalAvail = filteredSites.sumOf { it.available }
    val totalMonth = filteredSites.sumOf { it.month }
    val totalAll = filteredSites.sumOf { it.total }
    val totalDl = filteredSites.sumOf { it.downloads }

    // Split by Content Type: root byContentType when "all", else derive from filtered sales (web parity).
    val ctData: Map<String, Pair<Double, Int>> = remember(byContentType, filteredSales, filterSite) {
        if (filterSite == "all" && byContentType.isNotEmpty()) {
            byContentType
        } else {
            val agg = mutableMapOf<String, Pair<Double, Int>>()
            for (s in filteredSales) {
                val ct = s.mediaType.uppercase()
                if (ct !in CONTENT_TYPE_COLORS) continue
                val cur = agg[ct]
                agg[ct] = if (cur == null) s.amount to s.downloads else (cur.first + s.amount) to (cur.second + s.downloads)
            }
            agg
        }
    }
    val ctRows = remember(ctData) {
        CONTENT_TYPE_COLORS.keys.map { id ->
            val v = ctData[id]
            Triple(id, v?.first ?: 0.0, v?.second ?: 0)
        }
    }
    val ctSum = ctRows.sumOf { it.second }
    val ctDlSum = ctRows.sumOf { it.third }
    val bestCt = remember(ctRows) { ctRows.maxWithOrNull(compareBy({ it.second }, { it.third })) }

    // Top niches from recent sales titles (web stop-words + download weighting).
    val topNiches = remember(filteredSales) {
        val wordCounts = mutableMapOf<String, Int>()
        for (r in filteredSales) {
            val dl = r.downloads.coerceAtLeast(1)
            val words = r.title.lowercase().replace(Regex("[^a-z0-9\\s]"), " ").split(Regex("\\s+"))
            for (w in words) {
                if (w.length < 3 || w.all { it.isDigit() } || w in EARNINGS_STOP_WORDS) continue
                wordCounts[w] = (wordCounts[w] ?: 0) + dl
            }
        }
        wordCounts.entries.sortedByDescending { it.value }.take(6)
    }

    // Portfolio counts respect the site filter (web parity).
    val (psApp, psPen, psRej) = remember(portfolioBySite, filterSite) {
        var a = 0
        var p = 0
        var r = 0
        for ((site, t) in portfolioBySite) {
            if (filterSite == "all" || site == filterSite) {
                a += t.first
                p += t.second
                r += t.third
            }
        }
        Triple(a, p, r)
    }
    val filteredPortfolio = remember(portfolioItems, filterSite, psFilter) {
        portfolioItems.filter { it ->
            val siteOk = filterSite == "all" || it.platform.lowercase().contains(filterSite)
            val stOk = psFilter == "all" || it.status.lowercase() == psFilter
            siteOk && stOk
        }.take(30)
    }
    val filteredPayments = remember(payments, filterSite) {
        payments.filter { filterSite == "all" || it.platform.lowercase().contains(filterSite) }
    }

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            HubCard(palette = palette) {
                HubSectionHeader("⚡ Live Earnings Sync", badge = "Bookmarklet", palette = palette)
                Text(
                    "Drag the golden button to your browser Bookmark Bar. Whenever you open your contributor dashboard in your normal browser, click it once to push live earnings straight to Firebase (syncs Web, Desktop & Android instantly).",
                    color = palette.muted,
                    fontSize = 12.sp
                )
                Spacer(Modifier.height(10.dp))
                HubGoldButton(if (copiedBookmarklet) "✅ Copied!" else "📋 Copy Bookmarklet Code", palette, modifier = Modifier.fillMaxWidth()) {
                    clipboardManager.setText(AnnotatedString(ApiClient.buildLiveSyncBookmarklet(settings.firebaseUrl, settings.firebaseSecret)))
                    copiedBookmarklet = true
                    onNotify("📋 Copied Bookmarklet! Create a bookmark in your browser and paste this as the URL.")
                }
            }
        }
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
                DailyStackedBarChart(dailyPoints, palette)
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
                val fSiteTotalSum = filteredSites.sumOf { it.total }
                if (fSiteTotalSum > 0) {
                    Row(modifier = Modifier.fillMaxWidth().height(12.dp).clip(RoundedCornerShape(6.dp))) {
                        filteredSites.forEach { s ->
                            val col = AppCatalog.platforms.firstOrNull { it.id == s.id }?.color ?: palette.gold
                            Box(Modifier.weight(s.total.toFloat().coerceAtLeast(0.01f)).fillMaxHeight().background(col))
                        }
                    }
                    Spacer(Modifier.height(10.dp))
                }
                filteredSites.forEach { s ->
                    val pct = if (fSiteTotalSum > 0) (s.total / fSiteTotalSum * 100.0) else 0.0
                    val col = AppCatalog.platforms.firstOrNull { it.id == s.id }?.color ?: palette.gold
                    Column(modifier = Modifier.padding(vertical = 6.dp)) {
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                                val pInfo = AppCatalog.platforms.firstOrNull { it.id == s.id }
                                if (pInfo != null) PlatformBadgeIcon(pInfo, 20)
                                Text(s.name, color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 13.sp)
                            }
                            Text(String.format(Locale.US, "$%.2f (%.1f%%)", s.total, pct), color = palette.muted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        }
                        Spacer(Modifier.height(5.dp))
                        LinearProgressIndicator(
                            progress = { (pct / 100.0).toFloat().coerceIn(0f, 1f) },
                            modifier = Modifier.fillMaxWidth().height(7.dp).clip(RoundedCornerShape(4.dp)),
                            color = col,
                            trackColor = palette.border
                        )
                        Spacer(Modifier.height(3.dp))
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                            Text(String.format(Locale.US, "Available: $%.2f", s.available), color = palette.muted, fontSize = 11.sp)
                            Text("${s.downloads} sales/downloads", color = palette.muted, fontSize = 11.sp)
                        }
                    }
                }
                if (filteredSites.isEmpty()) Text("No platform data yet.", color = palette.muted, fontSize = 12.sp)
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("🎨 Split by Content Type", badge = "Video · Photo · Vector · PSD · Audio", palette = palette)
                val ctDenom = maxOf(if (ctSum > 0) ctSum else ctDlSum.toDouble(), 0.01)
                if (ctSum > 0 || ctDlSum > 0) {
                    Row(modifier = Modifier.fillMaxWidth().height(12.dp).clip(RoundedCornerShape(6.dp))) {
                        ctRows.forEach { (id, amt, dl) ->
                            val metric = if (ctSum > 0) amt else dl.toDouble()
                            if (metric > 0) {
                                Box(Modifier.weight(metric.toFloat().coerceAtLeast(0.01f)).fillMaxHeight().background(CONTENT_TYPE_COLORS[id] ?: palette.gold))
                            }
                        }
                    }
                    Spacer(Modifier.height(10.dp))
                }
                ctRows.forEach { (id, amt, dl) ->
                    val metric = if (ctSum > 0) amt else dl.toDouble()
                    val pct = if (ctSum > 0 || ctDlSum > 0) (metric / ctDenom * 100.0) else 0.0
                    val col = CONTENT_TYPE_COLORS[id] ?: palette.gold
                    val label = AppCatalog.contentTypes.firstOrNull { it.id == id }?.label ?: id
                    Column(modifier = Modifier.padding(vertical = 6.dp)) {
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                            Text(label, color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 13.sp)
                            Text(String.format(Locale.US, "$%.2f (%d sales)", amt, dl), color = palette.muted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        }
                        Spacer(Modifier.height(5.dp))
                        LinearProgressIndicator(
                            progress = { (pct / 100.0).toFloat().coerceIn(0f, 1f) },
                            modifier = Modifier.fillMaxWidth().height(7.dp).clip(RoundedCornerShape(4.dp)),
                            color = col,
                            trackColor = palette.border
                        )
                        Spacer(Modifier.height(3.dp))
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                            Text("$dl sales/downloads", color = palette.muted, fontSize = 11.sp)
                            Text(String.format(Locale.US, "%.1f%% share", pct), color = palette.muted, fontSize = 11.sp)
                        }
                    }
                }
                if (ctSum <= 0 && ctDlSum <= 0) Text("No content-type earnings yet. Run Earnings Sync to load.", color = palette.muted, fontSize = 12.sp)
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("📅 Day by Day", badge = "Recent 7 Days", palette = palette)
                val rows = dailyPoints.takeLast(30).reversed()
                if (rows.isEmpty()) {
                    Text("No daily records yet.", color = palette.muted, fontSize = 12.sp)
                } else {
                    Row(modifier = Modifier.fillMaxWidth().padding(bottom = 4.dp)) {
                        Text("Date", color = palette.muted, fontSize = 10.5.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.weight(1.5f))
                        Text("Adobe", color = palette.muted, fontSize = 10.5.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.weight(1f), textAlign = androidx.compose.ui.text.style.TextAlign.End)
                        Text("Shutter", color = palette.muted, fontSize = 10.5.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.weight(1f), textAlign = androidx.compose.ui.text.style.TextAlign.End)
                        Text("Pond5 / FP", color = palette.muted, fontSize = 10.5.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.weight(1f), textAlign = androidx.compose.ui.text.style.TextAlign.End)
                        Text("Total", color = palette.muted, fontSize = 10.5.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.weight(1f), textAlign = androidx.compose.ui.text.style.TextAlign.End)
                    }
                    rows.forEach { r ->
                        val a = if (filterSite == "all" || filterSite == "adobe") r.adobe else 0.0
                        val s = if (filterSite == "all" || filterSite == "shutterstock") r.shutterstock else 0.0
                        val p = if (filterSite == "all" || filterSite == "pond5") r.pond5 else 0.0
                        val f = if (filterSite == "all" || filterSite == "freepik") r.freepik else 0.0
                        Row(modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
                            Text(r.label.ifBlank { r.date }, color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1.5f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(String.format(Locale.US, "$%.2f", a), color = palette.text, fontSize = 12.sp, modifier = Modifier.weight(1f), textAlign = androidx.compose.ui.text.style.TextAlign.End)
                            Text(String.format(Locale.US, "$%.2f", s), color = palette.text, fontSize = 12.sp, modifier = Modifier.weight(1f), textAlign = androidx.compose.ui.text.style.TextAlign.End)
                            Text(String.format(Locale.US, "$%.2f", p + f), color = palette.text, fontSize = 12.sp, modifier = Modifier.weight(1f), textAlign = androidx.compose.ui.text.style.TextAlign.End)
                            Text(String.format(Locale.US, "$%.2f", a + s + p + f), color = palette.gold, fontSize = 12.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f), textAlign = androidx.compose.ui.text.style.TextAlign.End)
                        }
                    }
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("🧾 Payments History", badge = "Live Sync", palette = palette)
                if (filteredPayments.isEmpty()) {
                    Text("No payout received yet.", color = palette.muted, fontSize = 12.sp)
                } else {
                    filteredPayments.forEach { p ->
                        Row(modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(p.platform, color = palette.text, fontSize = 12.5.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                                Text("${p.date} · ${p.status}", color = palette.muted, fontSize = 11.sp)
                            }
                            Text(String.format(Locale.US, "$%.2f", p.amount), color = palette.gold, fontWeight = FontWeight.Black, fontSize = 13.sp)
                        }
                    }
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("📂 Live Portfolio Status", badge = "Approved · Pending · Rejected", palette = palette)
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Box(Modifier.clip(RoundedCornerShape(999.dp)).background(palette.green.copy(alpha = 0.14f)).padding(horizontal = 9.dp, vertical = 4.dp)) {
                        Text("✅ Approved: $psApp", color = palette.green, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold)
                    }
                    Box(Modifier.clip(RoundedCornerShape(999.dp)).background(palette.cardAlt).padding(horizontal = 9.dp, vertical = 4.dp)) {
                        Text("⏳ Pending: $psPen", color = palette.text, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold)
                    }
                    Box(Modifier.clip(RoundedCornerShape(999.dp)).background(palette.red.copy(alpha = 0.14f)).padding(horizontal = 9.dp, vertical = 4.dp)) {
                        Text("❌ Rejected: $psRej", color = palette.red, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold)
                    }
                }
                Spacer(Modifier.height(10.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubPill("All", psFilter == "all", palette, onClick = { psFilter = "all" })
                    HubPill("⏳ Pending", psFilter == "pending", palette, onClick = { psFilter = "pending" })
                    HubPill("✅ Approved", psFilter == "approved", palette, onClick = { psFilter = "approved" })
                    HubPill("❌ Rejected", psFilter == "rejected", palette, onClick = { psFilter = "rejected" })
                }
                Spacer(Modifier.height(10.dp))
                if (filteredPortfolio.isEmpty()) {
                    Text("Run Earnings Sync to load live Approved / Pending / Rejected files from your stock accounts.", color = palette.muted, fontSize = 12.sp)
                } else {
                    filteredPortfolio.forEach { it ->
                        val st = it.status.lowercase()
                        val stCol = when (st) {
                            "approved" -> palette.green
                            "rejected" -> palette.red
                            else -> palette.gold
                        }
                        val stLabel = when (st) {
                            "approved" -> "✅ Approved"
                            "rejected" -> "❌ Rejected"
                            else -> "⏳ Pending"
                        }
                        Row(modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            if (it.thumbUrl.isNotBlank()) {
                                AsyncImage(model = it.thumbUrl, contentDescription = it.title, contentScale = ContentScale.Crop, modifier = Modifier.size(46.dp).clip(RoundedCornerShape(8.dp)).background(palette.cardAlt))
                            } else {
                                Box(modifier = Modifier.size(46.dp).clip(RoundedCornerShape(8.dp)).background(palette.cardAlt), contentAlignment = Alignment.Center) {
                                    Text("📄", fontSize = 16.sp)
                                }
                            }
                            Column(modifier = Modifier.weight(1f)) {
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Text(it.platform, color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.ExtraBold)
                                    Box(Modifier.clip(RoundedCornerShape(999.dp)).background(stCol.copy(alpha = 0.14f)).padding(horizontal = 7.dp, vertical = 2.dp)) {
                                        Text(stLabel, color = stCol, fontSize = 9.5.sp, fontWeight = FontWeight.ExtraBold)
                                    }
                                }
                                Text(it.title.ifBlank { "--" }, color = palette.text, fontSize = 12.5.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                if (it.id.isNotBlank()) Text("ID: ${it.id}", color = palette.muted, fontSize = 11.sp)
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Text(it.mediaType, color = palette.muted, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                    if (it.reason.isNotBlank()) Text(it.reason, color = palette.red, fontSize = 11.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                                }
                            }
                        }
                    }
                }
            }
        }
        if (bestSellers.isNotEmpty()) {
            item {
                HubCard(palette = palette) {
                    HubSectionHeader("🏆 Best Sellers & Top Niches", badge = "Top ${bestSellers.size}", palette = palette)
                    if (topNiches.isNotEmpty() || (bestCt != null && (bestCt.second > 0 || bestCt.third > 0))) {
                        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            if (bestCt != null && (bestCt.second > 0 || bestCt.third > 0)) {
                                val ctLabel = AppCatalog.contentTypes.firstOrNull { it.id == bestCt.first }?.label ?: bestCt.first
                                Box(
                                    Modifier.clip(RoundedCornerShape(999.dp)).background(palette.green.copy(alpha = 0.14f))
                                        .border(1.dp, palette.green.copy(alpha = 0.4f), RoundedCornerShape(999.dp)).padding(horizontal = 10.dp, vertical = 5.dp)
                                ) {
                                    Text("⭐ Best Category: $ctLabel (${String.format(Locale.US, "$%.2f", bestCt.second)})", color = palette.green, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold)
                                }
                            }
                            topNiches.forEach { (w, cnt) ->
                                val label = w.replaceFirstChar { it.uppercaseChar() }
                                Box(
                                    Modifier.clip(RoundedCornerShape(999.dp)).background(palette.goldSoft)
                                        .border(1.dp, palette.gold.copy(alpha = 0.4f), RoundedCornerShape(999.dp)).padding(horizontal = 10.dp, vertical = 5.dp)
                                ) {
                                    Text("🔥 $label · $cnt", color = palette.text, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                }
                            }
                        }
                        Spacer(Modifier.height(10.dp))
                    } else {
                        Text("Sync live earnings to detect your highest-converting niches & keywords.", color = palette.muted, fontSize = 12.sp)
                        Spacer(Modifier.height(10.dp))
                    }
                    bestSellers.forEach { b ->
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
                            put("fileName", pair.mainName); put("fileUrl", fileUrl); put("r2Key", r2Key)
                            if (previewUrl.isNotBlank()) put("previewUrl", previewUrl)
                            put("title", itemTitle); put("description", itemTitle); put("keywords", JSONArray())
                            put("contentType", pair.contentType); put("fileSize", AppCatalog.formatBytes(pair.mainBytes.size.toLong()))
                            put("fileFormat", pair.mainName.substringAfterLast('.', "").uppercase())
                            put("isAI", isAi); put("autoConvertVector", autoConvertVector)
                            put("targets", JSONArray(tList)); put("status", "pending"); put("createdAt", System.currentTimeMillis())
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

    val csvFileName = remember { "automation-hub-queue-${SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())}.csv" }
    val csvExporter = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/csv")) { uri ->
        if (uri != null) {
            scope.launch {
                runCatching {
                    val csv = buildQueueCsv(queueItems)
                    ctx.contentResolver.openOutputStream(uri)?.use { it.write(csv.toByteArray(Charsets.UTF_8)) }
                        ?: throw RuntimeException("Cannot open file")
                    onNotify("📥 Exported ${queueItems.size} item(s) to CSV")
                }.onFailure { onNotify("CSV export error: ${it.message}") }
            }
        }
    }

    val kwList = remember(keywordsText) { keywordsText.split(",").map { it.trim() }.filter { it.isNotEmpty() } }

    editingItem?.let { item ->
        EditQueueItemDialog(
            item = item, palette = palette, settings = settings, lockedSites = lockedSites, formatRules = formatRules,
            onDismiss = { editingItem = null },
            onSaved = { editingItem = null; onNotify("✅ Updated ${item.fileName}"); onRefresh() },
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
                    HubSecondaryButton(if (pickedUris.isEmpty()) "📁 Select Files" else "📁 ${pickedUris.size} file(s)", palette, enabled = !uploading, modifier = Modifier.weight(1f)) {
                        filePicker.launch(arrayOf("*/*"))
                    }
                    HubSecondaryButton("📦 Smart ZIP", palette, enabled = !uploading, modifier = Modifier.weight(1f)) {
                        zipPicker.launch(arrayOf("application/zip", "application/x-zip-compressed", "*/*"))
                    }
                }

                if (pickedUris.isNotEmpty()) {
                    Spacer(Modifier.height(10.dp))
                    LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        items(pickedUris, key = { it.toString() }) { uri ->
                            val name = queryDisplayName(ctx, uri)
                            val sizeBytes = queryFileSize(ctx, uri)
                            val ext = name.substringAfterLast('.', "").lowercase()
                            Column(
                                modifier = Modifier
                                    .width(128.dp)
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(palette.cardAlt)
                                    .border(1.dp, palette.border, RoundedCornerShape(12.dp))
                                    .padding(8.dp)
                            ) {
                                when {
                                    ext in setOf("jpg", "jpeg", "png", "webp", "gif") -> {
                                        AsyncImage(
                                            model = uri,
                                            contentDescription = name,
                                            contentScale = ContentScale.Crop,
                                            modifier = Modifier.size(64.dp).clip(RoundedCornerShape(8.dp)).background(palette.card)
                                        )
                                    }
                                    ext in setOf("mp4", "mov", "webm", "avi", "m4v") -> {
                                        Box(modifier = Modifier.size(64.dp).clip(RoundedCornerShape(8.dp)).background(palette.card), contentAlignment = Alignment.Center) {
                                            Text("🎬", fontSize = 24.sp)
                                        }
                                    }
                                    ext in setOf("mp3", "wav", "ogg", "flac", "m4a", "aac", "aiff") -> {
                                        Box(modifier = Modifier.size(64.dp).clip(RoundedCornerShape(8.dp)).background(palette.card), contentAlignment = Alignment.Center) {
                                            Text("🎵", fontSize = 24.sp)
                                        }
                                    }
                                    ext in setOf("eps", "ai", "svg") -> {
                                        Box(modifier = Modifier.size(64.dp).clip(RoundedCornerShape(8.dp)).background(palette.card), contentAlignment = Alignment.Center) {
                                            Text("✒️", fontSize = 24.sp)
                                        }
                                    }
                                    else -> {
                                        Box(modifier = Modifier.size(64.dp).clip(RoundedCornerShape(8.dp)).background(palette.card), contentAlignment = Alignment.Center) {
                                            Text("📄", fontSize = 24.sp)
                                        }
                                    }
                                }
                                Spacer(Modifier.height(6.dp))
                                Text(name, color = palette.text, fontSize = 11.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(AppCatalog.formatBytes(sizeBytes), color = palette.muted, fontSize = 10.sp)
                                if (ext in setOf("eps", "ai", "svg")) {
                                    Text("${ext.uppercase()} — JPG preview is generated on upload", color = palette.muted, fontSize = 9.sp)
                                }
                            }
                        }
                    }
                }

                Spacer(Modifier.height(10.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AppCatalog.contentTypes.forEach { ct ->
                        HubPill(ct.label, ct.id == contentType, palette, onClick = { contentType = ct.id })
                    }
                }

                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubPill(if (isAi) "🤖 AI Generated: ON" else "🤖 AI Generated: OFF", isAi, palette, accent = Color(0xFFEC4899)) { isAi = !isAi }
                    if (contentType == "VECTOR") {
                        HubPill(if (autoConvertVector) "✨ Auto EPS 10: ON" else "Auto EPS 10: OFF", autoConvertVector, palette, accent = palette.green) { autoConvertVector = !autoConvertVector }
                    }
                }

                Spacer(Modifier.height(10.dp))
                AppCatalog.platforms.chunked(2).forEach { row ->
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        row.forEach { p ->
                            val ok = p.id in allowed
                            val sel = ok && p.id in selectedTargets
                            val note = when {
                                ok && sel -> "Selected for upload"
                                ok -> "Tap to include"
                                p.id in lockedSites -> "🔒 Account Locked"
                                AppCatalog.isFormatPaused(p.id, contentType, formatRules) -> "⏸ Format Paused"
                                p.harPending -> "Paused (HAR pending)"
                                isAi && p.id in AppCatalog.aiBlockedPlatforms -> "AI not allowed"
                                else -> "Unsupported type"
                            }
                            PlatformSelectCard(p, sel, ok, note, palette, Modifier.weight(1f)) {
                                selectedTargets = if (sel) selectedTargets - p.id else selectedTargets + p.id
                            }
                        }
                        if (row.size == 1) Spacer(Modifier.weight(1f))
                    }
                    Spacer(Modifier.height(6.dp))
                }

                Spacer(Modifier.height(6.dp))
                HubInput(title, { title = it }, "Title (Commercial SEO)", palette, placeholder = "e.g. Modern abstract golden waves background")
                Spacer(Modifier.height(8.dp))
                HubInput(keywordsText, { keywordsText = it }, "Keywords (comma-separated)", palette, placeholder = "abstract, gold, wave, modern...", minLines = 2, maxLines = 4)

                Spacer(Modifier.height(12.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubSecondaryButton(if (aiBusy) "Generating..." else "✨ AI Metadata", palette, enabled = !aiBusy, modifier = Modifier.weight(1f)) {
                        val fn = if (pickedUris.isNotEmpty()) queryDisplayName(ctx, pickedUris.first()) else title.ifBlank { "vector_design.eps" }
                        scope.launch {
                            aiBusy = true
                            runCatching {
                                val (t, _, kws) = ApiClient.generateAiMetadata(settings, fn, contentType)
                                title = t; keywordsText = kws.joinToString(", ")
                                onNotify("✨ Generated ${kws.size} SEO keywords")
                            }.onFailure { onNotify(it.message ?: "AI failed") }
                            aiBusy = false
                        }
                    }
                    HubGoldButton(if (uploading) "Uploading..." else "Upload Queue", palette, enabled = !uploading && pickedUris.isNotEmpty() && selectedTargets.isNotEmpty(), modifier = Modifier.weight(1f)) {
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
                                        put("fileName", fname); put("fileUrl", fileUrl); put("r2Key", r2Key)
                                        put("title", itemTitle); put("description", itemTitle); put("keywords", JSONArray(cleanKws))
                                        put("contentType", contentType); put("fileSize", AppCatalog.formatBytes(bytes.size.toLong()))
                                        put("fileFormat", fname.substringAfterLast('.', "").uppercase())
                                        put("isAI", isAi); put("autoConvertVector", autoConvertVector)
                                        put("targets", JSONArray(selectedTargets.toList())); put("status", "pending"); put("createdAt", System.currentTimeMillis())
                                    }
                                    ApiClient.fbPost(settings, ctInfo.queueNode, payload.toString())
                                    done++
                                }.onFailure { onNotify("Upload error: ${it.message}") }
                            }
                            uploading = false; pickedUris = emptyList(); title = ""; keywordsText = ""
                            onNotify("✅ Queued $done file(s)!"); onRefresh()
                        }
                    }
                }
            }
        }

        item {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Text("Queue (${queueItems.size})", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubPill("📥 Export CSV", true, palette) {
                        if (queueItems.isEmpty()) {
                            onNotify("No queue items to export")
                        } else {
                            csvExporter.launch(csvFileName)
                        }
                    }
                    val missingMeta = queueItems.filter { (it.status == "pending" || it.status == "partial_failed") && (it.title.isBlank() || it.keywords.size < 5) }
                    if (missingMeta.isNotEmpty()) {
                        HubPill(if (bulkAiBusy) "AI..." else "✨ Bulk AI (${missingMeta.size})", true, palette, enabled = !bulkAiBusy) {
                            scope.launch {
                                bulkAiBusy = true
                                var updated = 0
                                for (qi in missingMeta) {
                                    runCatching {
                                        val (t, d, kws) = ApiClient.generateAiMetadata(settings, qi.fileName, qi.contentType)
                                        val patch = JSONObject().apply { put("title", t); put("description", d); put("keywords", JSONArray(kws)) }.toString()
                                        ApiClient.fbPatch(settings, "${qi.queueNode}/${qi.id}", patch)
                                        updated++
                                    }
                                }
                                bulkAiBusy = false
                                onNotify("✨ Bulk AI filled $updated/${missingMeta.size} item(s)")
                                onRefresh()
                            }
                        }
                    }
                    val failedItems = queueItems.filter { it.status == "failed" || it.status == "partial_failed" }
                    if (failedItems.isNotEmpty()) {
                        HubPill("🔄 Retry (${failedItems.size})", true, palette, accent = palette.green) {
                            scope.launch {
                                failedItems.forEach { fi -> ApiClient.fbPatch(settings, "${fi.queueNode}/${fi.id}", """{"status":"pending","retryCount":0}""") }
                                onNotify("🔄 Reset ${failedItems.size} failed item(s)")
                                onRefresh()
                            }
                        }
                    }
                }
            }
        }

        items(queueItems, key = { "${it.queueNode}_${it.id}" }) { q ->
            HubCard(palette = palette, modifier = Modifier.clickable { editingItem = q }) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (q.thumbUrl.isNotBlank()) {
                        AsyncImage(model = q.thumbUrl, contentDescription = q.fileName, contentScale = ContentScale.Crop, modifier = Modifier.size(56.dp).clip(RoundedCornerShape(10.dp)).background(palette.cardAlt))
                    } else {
                        Box(modifier = Modifier.size(56.dp).clip(RoundedCornerShape(10.dp)).background(palette.cardAlt), contentAlignment = Alignment.Center) {
                            Text(q.contentType.take(3), color = palette.gold, fontWeight = FontWeight.Black, fontSize = 12.sp)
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
                HubInput(title, { title = it }, "Title", palette)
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
                        put("title", title.trim()); put("description", title.trim())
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
                .background(Brush.linearGradient(listOf(Color(0xFFFFD400), Color(0xFFFFAB00)))),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, contentDescription = null, tint = Color.Black, modifier = Modifier.size(18.dp))
        }
    }
}
