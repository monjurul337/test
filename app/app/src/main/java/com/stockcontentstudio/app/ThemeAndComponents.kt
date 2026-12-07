package com.stockcontentstudio.app

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import java.text.SimpleDateFormat
import java.util.*

data class HubPalette(
    val bg: Color,
    val card: Color,
    val cardAlt: Color,
    val border: Color,
    val text: Color,
    val muted: Color,
    val gold: Color,
    val goldSoft: Color,
    val green: Color,
    val red: Color,
    val heroStart: Color,
    val heroEnd: Color,
    val isDark: Boolean
)

fun hubPalette(dark: Boolean): HubPalette = if (dark) {
    HubPalette(
        bg = Color(0xFF070709),
        card = Color(0xFF121216),
        cardAlt = Color(0xFF1A1A20),
        border = Color(0xFF26262E),
        text = Color(0xFFF5F5F7),
        muted = Color(0xFF9A9AA6),
        gold = Color(0xFFFFC928),
        goldSoft = Color(0x22FFC928),
        green = Color(0xFF10B981),
        red = Color(0xFFEF4444),
        heroStart = Color(0xFF17140A),
        heroEnd = Color(0xFF0C0C10),
        isDark = true
    )
} else {
    HubPalette(
        bg = Color(0xFFFFFDF6),
        card = Color(0xFFFFFFFF),
        cardAlt = Color(0xFFFFF8E1),
        border = Color(0xFFF1E6C8),
        text = Color(0xFF18150E),
        muted = Color(0xFF6B6352),
        gold = Color(0xFFE5A400),
        goldSoft = Color(0x22F5B800),
        green = Color(0xFF059669),
        red = Color(0xFFDC2626),
        heroStart = Color(0xFF1D180B),
        heroEnd = Color(0xFF2D240E),
        isDark = false
    )
}

@Composable
fun MjBrandBadge(sizeDp: Int = 34) {
    Box(
        modifier = Modifier
            .size(sizeDp.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(Color.Black)
            .border(1.dp, Color(0x44FFC928), RoundedCornerShape(10.dp)),
        contentAlignment = Alignment.Center
    ) {
        Image(
            painter = painterResource(id = R.drawable.ic_launcher_mj_fg),
            contentDescription = "MJ Logo",
            modifier = Modifier.fillMaxSize().padding(2.dp)
        )
    }
}

fun computeDhakaCountdown(scheduleTime: String, nowMs: Long): String {
    val parts = scheduleTime.split(":")
    val th = parts.getOrNull(0)?.toIntOrNull() ?: 10
    val tm = parts.getOrNull(1)?.toIntOrNull() ?: 0
    val tz = TimeZone.getTimeZone("Asia/Dhaka")
    val nowCal = Calendar.getInstance(tz).apply { timeInMillis = nowMs }
    val nextCal = Calendar.getInstance(tz).apply {
        timeInMillis = nowMs
        set(Calendar.HOUR_OF_DAY, th)
        set(Calendar.MINUTE, tm)
        set(Calendar.SECOND, 0)
        set(Calendar.MILLISECOND, 0)
        if (timeInMillis <= nowMs) add(Calendar.DAY_OF_MONTH, 1)
    }
    val diffSec = ((nextCal.timeInMillis - nowCal.timeInMillis) / 1000L).coerceAtLeast(0L)
    val h = diffSec / 3600L
    val m = (diffSec % 3600L) / 60L
    return "${h}h ${m}m"
}

@Composable
fun DhakaOrbitalClock(gold: Color, modifier: Modifier = Modifier) {
    var nowMs by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) {
        while (true) {
            nowMs = System.currentTimeMillis()
            delay(1000L)
        }
    }
    val tz = remember { TimeZone.getTimeZone("Asia/Dhaka") }
    val cal = remember(nowMs) { Calendar.getInstance(tz).apply { timeInMillis = nowMs } }
    val timeStr = remember(nowMs) { SimpleDateFormat("hh:mm", Locale.US).apply { timeZone = tz }.format(Date(nowMs)) }
    val amPm = remember(nowMs) { SimpleDateFormat("a", Locale.US).apply { timeZone = tz }.format(Date(nowMs)) }
    val dateStr = remember(nowMs) { SimpleDateFormat("EEE, MMM d", Locale.US).apply { timeZone = tz }.format(Date(nowMs)) }
    val secSweep = (cal.get(Calendar.SECOND) / 60f) * 360f
    val minSweep = (cal.get(Calendar.MINUTE) / 60f) * 360f

    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = modifier) {
        Text(dateStr, color = Color(0xFFD6C79C), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(4.dp))
        Box(contentAlignment = Alignment.Center, modifier = Modifier.size(92.dp)) {
            Canvas(modifier = Modifier.fillMaxSize()) {
                val pad1 = 4.dp.toPx()
                val pad2 = 11.dp.toPx()
                drawArc(
                    color = Color(0x28FFC928),
                    startAngle = 0f,
                    sweepAngle = 360f,
                    useCenter = false,
                    topLeft = Offset(pad1, pad1),
                    size = Size(size.width - pad1 * 2, size.height - pad1 * 2),
                    style = Stroke(width = 3.dp.toPx())
                )
                drawArc(
                    color = gold,
                    startAngle = -90f,
                    sweepAngle = secSweep.coerceAtLeast(8f),
                    useCenter = false,
                    topLeft = Offset(pad1, pad1),
                    size = Size(size.width - pad1 * 2, size.height - pad1 * 2),
                    style = Stroke(width = 3.dp.toPx(), cap = StrokeCap.Round)
                )
                drawArc(
                    color = Color(0x22FFFFFF),
                    startAngle = 0f,
                    sweepAngle = 360f,
                    useCenter = false,
                    topLeft = Offset(pad2, pad2),
                    size = Size(size.width - pad2 * 2, size.height - pad2 * 2),
                    style = Stroke(width = 2.dp.toPx())
                )
                drawArc(
                    color = Color(0xFFFFE082),
                    startAngle = -90f,
                    sweepAngle = minSweep.coerceAtLeast(10f),
                    useCenter = false,
                    topLeft = Offset(pad2, pad2),
                    size = Size(size.width - pad2 * 2, size.height - pad2 * 2),
                    style = Stroke(width = 2.dp.toPx(), cap = StrokeCap.Round)
                )
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(timeStr, color = Color.White, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold)
                Text(amPm, color = gold, fontSize = 10.sp, fontWeight = FontWeight.Bold)
            }
        }
    }
}

@Composable
fun DailyStackedBarChart(daily: List<DailyPoint>, palette: HubPalette) {
    val pts = daily.takeLast(10)
    if (pts.isEmpty()) {
        Text("No daily chart points synced yet.", color = palette.muted, fontSize = 12.sp)
        return
    }
    val maxVal = (pts.maxOfOrNull { it.total() } ?: 1.0).coerceAtLeast(0.5)
    Column {
        Canvas(modifier = Modifier.fillMaxWidth().height(130.dp)) {
            val barCount = pts.size
            val slotW = size.width / barCount
            val barW = (slotW * 0.56f).coerceAtLeast(8f)
            pts.forEachIndexed { idx, pt ->
                val x = idx * slotW + (slotW - barW) / 2f
                val segments = listOf(
                    pt.adobe to Color(0xFFFF3366),
                    pt.shutterstock to Color(0xFFEE2B24),
                    pt.pond5 to Color(0xFF7C3AED),
                    pt.freepik to Color(0xFF0EA5E9),
                    pt.vecteezy to Color(0xFFF59E0B),
                    pt.istock to Color(0xFF00875A),
                )
                var curBottom = size.height
                segments.forEach { (v, col) ->
                    if (v > 0.0) {
                        val segH = ((v / maxVal) * (size.height - 8f)).toFloat().coerceAtLeast(3f)
                        drawRoundRect(
                            color = col,
                            topLeft = Offset(x, curBottom - segH),
                            size = Size(barW, segH),
                            cornerRadius = CornerRadius(4f, 4f)
                        )
                        curBottom -= segH
                    }
                }
            }
        }
        Spacer(Modifier.height(6.dp))
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            pts.forEach { pt ->
                Text(pt.label.take(6), color = palette.muted, fontSize = 9.sp)
            }
        }
    }
}

@Composable
fun SeoScorePill(title: String, keywords: List<String>, palette: HubPalette) {
    val score = AppCatalog.seoScore(title, keywords)
    val col = when {
        score >= 75 -> palette.green
        score >= 45 -> palette.gold
        else -> palette.red
    }
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(999.dp))
            .background(col.copy(alpha = 0.14f))
            .padding(horizontal = 8.dp, vertical = 2.dp)
    ) {
        Text("SEO $score% · ${keywords.size} kw", color = col, fontSize = 10.sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
fun StatusPill(status: String, palette: HubPalette) {
    val col = when (status.lowercase()) {
        "submitted" -> palette.green
        "failed" -> palette.red
        "partial_failed", "processing" -> palette.gold
        else -> palette.muted
    }
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(999.dp))
            .background(col.copy(alpha = 0.16f))
            .padding(horizontal = 8.dp, vertical = 3.dp)
    ) {
        Text(status.uppercase(), color = col, fontSize = 9.sp, fontWeight = FontWeight.ExtraBold)
    }
}

data class NavTab(val id: String, val label: String, val icon: ImageVector)

val HUB_TABS = listOf(
    NavTab("home", "Home", Icons.Rounded.Dashboard),
    NavTab("earnings", "Earnings", Icons.Rounded.AttachMoney),
    NavTab("queue", "Queue", Icons.Rounded.CloudUpload),
    NavTab("schedule", "Schedule", Icons.Rounded.CalendarMonth),
    NavTab("vpn", "VPN", Icons.Rounded.Shield),
    NavTab("control", "Control", Icons.Rounded.Bolt),
)

@Composable
fun FloatingPillNavBar(
    selectedTab: String,
    palette: HubPalette,
    onSelect: (String) -> Unit
) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .background(Brush.verticalGradient(listOf(Color.Transparent, palette.bg.copy(alpha = 0.94f), palette.bg)))
            .navigationBarsPadding()
            .padding(horizontal = 14.dp, vertical = 10.dp),
        contentAlignment = Alignment.Center
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(28.dp))
                .background(if (palette.isDark) Color(0xFF15151B) else Color(0xFF18150E))
                .border(1.dp, Color(0x33FFC928), RoundedCornerShape(28.dp))
                .padding(horizontal = 6.dp, vertical = 6.dp),
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically
        ) {
            HUB_TABS.forEach { tab ->
                val active = tab.id == selectedTab
                Column(
                    modifier = Modifier
                        .clip(RoundedCornerShape(20.dp))
                        .background(if (active) Color(0xFFFFC928) else Color.Transparent)
                        .clickable { onSelect(tab.id) }
                        .padding(horizontal = 10.dp, vertical = 7.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Icon(
                        imageVector = tab.icon,
                        contentDescription = tab.label,
                        tint = if (active) Color.Black else Color(0xFFB5B5C0),
                        modifier = Modifier.size(19.dp)
                    )
                    Text(
                        text = tab.label,
                        color = if (active) Color.Black else Color(0xFFB5B5C0),
                        fontSize = 9.sp,
                        fontWeight = if (active) FontWeight.ExtraBold else FontWeight.Medium
                    )
                }
            }
        }
    }
}

@Composable
fun HubCard(
    palette: HubPalette,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(palette.card)
            .border(1.dp, palette.border, RoundedCornerShape(18.dp))
            .padding(14.dp),
        content = content
    )
}
