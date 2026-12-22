package com.stockcontentstudio.app

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.expandHorizontally
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkHorizontally
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.CloudUpload
import androidx.compose.material.icons.filled.Code
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Hub
import androidx.compose.material.icons.filled.Payments
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.VpnKey
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import java.text.SimpleDateFormat
import java.util.*

data class HubPalette(
    val bg: Color,
    val card: Color,
    val cardAlt: Color,
    val inputBg: Color,
    val border: Color,
    val text: Color,
    val muted: Color,
    val gold: Color,
    val goldDeep: Color,
    val goldSoft: Color,
    val green: Color,
    val warn: Color,
    val red: Color,
    val heroStart: Color,
    val heroEnd: Color,
    val isDark: Boolean
)

fun hubPalette(dark: Boolean): HubPalette = if (dark) {
    // MJ Studio exact Dark theme palette
    HubPalette(
        bg = Color(0xFF0E0F14),
        card = Color(0xFF15151D),
        cardAlt = Color(0xFF2A2840),
        inputBg = Color(0xFF15151D),
        border = Color(0xFF262533),
        text = Color(0xFFF6F6FE),
        muted = Color(0xFFA6A4B8),
        gold = Color(0xFFA89CFE),
        goldDeep = Color(0xFF8C7DF5),
        goldSoft = Color(0x28A89CFE),
        green = Color(0xFFA89CFE),
        warn = Color(0xFFF59E0B),
        red = Color(0xFFEF4444),
        heroStart = Color(0xFF2A2840),
        heroEnd = Color(0xFF15151D),
        isDark = true
    )
} else {
    // MJ Studio exact Light theme palette
    HubPalette(
        bg = Color(0xFFF7F6FB),
        card = Color(0xFFFFFFFF),
        cardAlt = Color(0xFFE3DFF8),
        inputBg = Color(0xFFFFFFFF),
        border = Color(0xFFE4E2EF),
        text = Color(0xFF0F0E13),
        muted = Color(0xFF5F5D6B),
        gold = Color(0xFF5A4BDA),
        goldDeep = Color(0xFF4A3CC0),
        goldSoft = Color(0xFFE3DFF8),
        green = Color(0xFF5A4BDA),
        warn = Color(0xFFF59E0B),
        red = Color(0xFFEF4444),
        heroStart = Color(0xFF5A4BDA),
        heroEnd = Color(0xFF4A3CC0),
        isDark = false
    )
}

// v3.0.36 monu AppTypography (compact) + Shapes 8/12/16/20/28
val HubTypography = Typography(
    headlineSmall = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.ExtraBold, lineHeight = 24.sp),
    titleLarge = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.Bold, lineHeight = 21.sp),
    titleMedium = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.Bold, lineHeight = 19.sp),
    titleSmall = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, lineHeight = 17.sp),
    bodyMedium = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.Normal, lineHeight = 18.sp),
    bodySmall = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.Normal, lineHeight = 16.sp),
    labelMedium = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.SemiBold, lineHeight = 14.sp),
    labelSmall = TextStyle(fontSize = 10.sp, fontWeight = FontWeight.SemiBold, lineHeight = 13.sp, letterSpacing = 0.4.sp)
)

val HubShapes = Shapes(
    extraSmall = RoundedCornerShape(8.dp),
    small = RoundedCornerShape(12.dp),
    medium = RoundedCornerShape(16.dp),
    large = RoundedCornerShape(20.dp),
    extraLarge = RoundedCornerShape(28.dp)
)

@Composable
fun MjBrandBadge(sizeDp: Int = 34) {
    Box(
        modifier = Modifier
            .size(sizeDp.dp)
            .clip(CircleShape)
            .background(Color(0xFF0E0A20)),
        contentAlignment = Alignment.Center
    ) {
        Image(
            painter = painterResource(id = R.drawable.ic_launcher_mj_fg),
            contentDescription = "MJ Logo",
            modifier = Modifier.fillMaxSize().padding(2.dp)
        )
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
            .clip(RoundedCornerShape(20.dp))
            .background(palette.card)
            .border(1.dp, palette.text.copy(alpha = 0.09f), RoundedCornerShape(20.dp))
            .padding(14.dp),
        content = content
    )
}

@Composable
fun HubSectionHeader(
    title: String,
    badge: String? = null,
    palette: HubPalette,
    actionText: String? = null,
    onAction: (() -> Unit)? = null,
    icon: ImageVector? = null
) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(bottom = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (icon != null) {
            Box(
                modifier = Modifier.size(30.dp).clip(RoundedCornerShape(9.dp)).background(Color(0xFF5A4BDA)),
                contentAlignment = Alignment.Center
            ) {
                Icon(icon, contentDescription = null, tint = Color.White, modifier = Modifier.size(17.dp))
            }
        }
        Text(title, color = palette.text, style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (actionText != null && onAction != null) {
            Text(
                text = actionText,
                color = palette.muted,
                fontWeight = FontWeight.Medium,
                fontSize = 12.sp,
                modifier = Modifier.clip(RoundedCornerShape(8.dp)).clickable { onAction() }.padding(horizontal = 6.dp, vertical = 2.dp)
            )
        } else if (badge != null) {
            Text(badge, color = palette.muted, fontSize = 11.sp, fontWeight = FontWeight.Medium)
        }
    }
}

// v3.0.36 monu EmptyState: surfaceVariant 50%, padding 20, bodySmall centred
@Composable
fun HubEmptyState(text: String, palette: HubPalette, modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(palette.cardAlt.copy(alpha = 0.5f))
            .padding(20.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text, color = palette.muted,
            style = MaterialTheme.typography.bodySmall,
            textAlign = androidx.compose.ui.text.style.TextAlign.Center
        )
    }
}

@Composable
fun HubPill(
    label: String,
    selected: Boolean,
    palette: HubPalette,
    accent: Color = palette.gold,
    enabled: Boolean = true,
    dotColor: Color? = null,
    onClick: () -> Unit
) {
    val bg = when {
        !enabled -> Color.Transparent
        selected -> Color(0xFF5A4BDA)
        else -> Color.Transparent
    }
    val bd = when {
        selected -> Color.Transparent
        else -> palette.border
    }
    val fg = when {
        !enabled -> palette.muted.copy(alpha = 0.6f)
        selected -> Color.White
        else -> palette.muted
    }
    Row(
        modifier = Modifier
            .clip(RoundedCornerShape(99.dp))
            .background(bg)
            .border(1.dp, bd, RoundedCornerShape(99.dp))
            .clickable(enabled = enabled) { onClick() }
            .padding(horizontal = 9.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        if (dotColor != null) {
            Box(Modifier.size(8.dp).clip(CircleShape).background(dotColor))
        }
        Text(label, color = fg, fontSize = 11.5.sp, fontWeight = FontWeight.Medium, maxLines = 1)
    }
}

@Composable
fun HubGoldButton(
    text: String,
    palette: HubPalette,
    enabled: Boolean = true,
    greenStyle: Boolean = false,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(99.dp))
            .background(if (!enabled) palette.cardAlt else if (greenStyle) palette.green else Color(0xFF5A4BDA))
            .clickable(enabled = enabled) { onClick() }
            .padding(horizontal = 14.dp, vertical = 11.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = text,
            color = if (!enabled) palette.muted else (if (greenStyle && palette.isDark) Color(0xFF0E0F14) else Color.White),
            fontWeight = FontWeight.SemiBold,
            fontSize = 13.sp,
            maxLines = 1
        )
    }
}

@Composable
fun HubSecondaryButton(
    text: String,
    palette: HubPalette,
    enabled: Boolean = true,
    danger: Boolean = false,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    val col = if (danger) palette.red else palette.text
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(10.dp))
            .background(Color.Transparent)
            .border(1.dp, palette.border, RoundedCornerShape(10.dp))
            .clickable(enabled = enabled) { onClick() }
            .padding(horizontal = 13.dp, vertical = 10.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(text = text, color = if (enabled) col else palette.muted, fontWeight = FontWeight.Medium, fontSize = 12.5.sp, maxLines = 1)
    }
}

@Composable
fun HubInput(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    palette: HubPalette,
    placeholder: String = "",
    password: Boolean = false,
    minLines: Int = 1,
    maxLines: Int = 1,
    modifier: Modifier = Modifier
) {
    Column(modifier = modifier.fillMaxWidth()) {
        Text(label, color = palette.muted, fontSize = 12.sp, fontWeight = FontWeight.Medium, modifier = Modifier.padding(start = 2.dp, bottom = 4.dp))
        OutlinedTextField(
            value = value,
            onValueChange = onValueChange,
            placeholder = if (placeholder.isNotBlank()) ({ Text(placeholder, color = palette.muted.copy(alpha = 0.7f), fontSize = 12.5.sp) }) else null,
            singleLine = maxLines == 1,
            minLines = minLines,
            maxLines = maxLines,
            visualTransformation = if (password) PasswordVisualTransformation() else VisualTransformation.None,
            shape = RoundedCornerShape(8.dp),
            colors = OutlinedTextFieldDefaults.colors(
                focusedContainerColor = palette.inputBg,
                unfocusedContainerColor = palette.inputBg,
                focusedBorderColor = palette.gold,
                unfocusedBorderColor = palette.border,
                focusedTextColor = palette.text,
                unfocusedTextColor = palette.text,
                cursorColor = palette.gold
            ),
            modifier = Modifier.fillMaxWidth()
        )
    }
}

@Composable
fun PlatformBadgeIcon(platform: PlatformInfo, sizeDp: Int = 22) {
    val resId = when (platform.id.lowercase()) {
        "adobe" -> R.drawable.logo_adobe
        "shutterstock" -> R.drawable.logo_shutterstock
        "pond5" -> R.drawable.logo_pond5
        "freepik" -> R.drawable.logo_freepik
        "vecteezy" -> R.drawable.logo_vecteezy
        "istock" -> R.drawable.logo_istock
        else -> R.drawable.logo_adobe
    }
    Image(
        painter = painterResource(id = resId),
        contentDescription = platform.name,
        modifier = Modifier.size(sizeDp.dp).clip(RoundedCornerShape((sizeDp * 0.24f).dp))
    )
}

@Composable
fun PlatformSelectCard(
    platform: PlatformInfo,
    selected: Boolean,
    enabled: Boolean,
    note: String,
    palette: HubPalette,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    val bg = when {
        !enabled -> palette.cardAlt.copy(alpha = 0.5f)
        selected -> palette.card
        else -> palette.cardAlt
    }
    val bd = when {
        !enabled -> palette.border.copy(alpha = 0.55f)
        selected -> palette.gold
        else -> palette.border
    }
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(bg)
            .border(1.dp, bd, RoundedCornerShape(12.dp))
            .clickable(enabled = enabled) { onClick() }
            .padding(10.dp)
    ) {
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                PlatformBadgeIcon(platform, 20)
                Text(platform.name, color = if (enabled) palette.text else palette.muted, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
            }
            Text(if (!enabled) "🔒" else if (selected) "✓" else "○", color = if (selected) palette.gold else palette.muted, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
        }
        Spacer(Modifier.height(3.dp))
        Text(note, color = palette.muted, fontSize = 10.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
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
    return "${diffSec / 3600L}h ${(diffSec % 3600L) / 60L}m"
}

@Composable
fun DhakaOrbitalClock(gold: Color, palette: HubPalette, modifier: Modifier = Modifier) {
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
        Text(dateStr, color = palette.muted, fontSize = 11.sp, fontWeight = FontWeight.Medium)
        Spacer(Modifier.height(4.dp))
        Box(contentAlignment = Alignment.Center, modifier = Modifier.size(76.dp)) {
            Canvas(modifier = Modifier.fillMaxSize()) {
                val pad1 = 4.dp.toPx()
                val pad2 = 11.dp.toPx()
                drawArc(palette.border, 0f, 360f, false, Offset(pad1, pad1), Size(size.width - pad1 * 2, size.height - pad1 * 2), style = Stroke(3.dp.toPx()))
                drawArc(gold, -90f, secSweep.coerceAtLeast(8f), false, Offset(pad1, pad1), Size(size.width - pad1 * 2, size.height - pad1 * 2), style = Stroke(3.dp.toPx(), cap = StrokeCap.Round))
                drawArc(palette.border, 0f, 360f, false, Offset(pad2, pad2), Size(size.width - pad2 * 2, size.height - pad2 * 2), style = Stroke(2.dp.toPx()))
                drawArc(palette.muted, -90f, minSweep.coerceAtLeast(10f), false, Offset(pad2, pad2), Size(size.width - pad2 * 2, size.height - pad2 * 2), style = Stroke(2.dp.toPx(), cap = StrokeCap.Round))
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(timeStr, color = palette.text, fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
                Text(amPm, color = palette.muted, fontSize = 10.sp, fontWeight = FontWeight.Medium)
            }
        }
    }
}

@Composable
fun DailyStackedBarChart(daily: List<DailyPoint>, palette: HubPalette, filterSite: String = "all") {
    val pts = daily.takeLast(10)
    if (pts.isEmpty()) {
        Text("No daily chart points synced yet.", color = palette.muted, fontSize = 12.sp)
        return
    }
    fun pointVal(pt: DailyPoint): Double = when (filterSite) {
        "adobe" -> pt.adobe
        "shutterstock" -> pt.shutterstock
        "pond5" -> pt.pond5
        "freepik" -> pt.freepik
        "vecteezy" -> pt.vecteezy
        "istock" -> pt.istock
        else -> pt.total()
    }
    val maxVal = (pts.maxOfOrNull { pointVal(it) } ?: 1.0).coerceAtLeast(0.5)
    Column {
        Canvas(modifier = Modifier.fillMaxWidth().height(104.dp)) {
            val barCount = pts.size
            val slotW = size.width / barCount
            val barW = (slotW * 0.42f).coerceAtLeast(8f)
            pts.forEachIndexed { idx, pt ->
                val x = idx * slotW + (slotW - barW) / 2f
                val allSegs = listOf(
                    Triple("adobe", pt.adobe, Color(0xFF818CF8)),
                    Triple("shutterstock", pt.shutterstock, Color(0xFF8E94A6)),
                    Triple("pond5", pt.pond5, Color(0xFF565D75)),
                    Triple("freepik", pt.freepik, Color(0xFFB8BDC9)),
                    Triple("vecteezy", pt.vecteezy, Color(0xFF3E4356)),
                    Triple("istock", pt.istock, Color(0xFFD6D9E0)),
                )
                val segments = allSegs.filter { filterSite == "all" || it.first == filterSite }.map { it.second to it.third }
                var curBottom = size.height
                segments.forEach { (v, col) ->
                    if (v > 0.0) {
                        val segH = ((v / maxVal) * (size.height - 8f)).toFloat().coerceAtLeast(3f)
                        drawRoundRect(col, Offset(x, curBottom - segH), Size(barW, segH), CornerRadius(4f, 4f))
                        curBottom -= segH
                    }
                }
            }
        }
        Spacer(Modifier.height(8.dp))
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            pts.forEach { pt -> Text(pt.label.take(6), color = palette.muted, fontSize = 10.sp) }
        }
        if (filterSite == "all") {
            Spacer(Modifier.height(14.dp))
            val legend = listOf(
                "Adobe Stock" to Color(0xFF818CF8), "Shutterstock" to Color(0xFF8E94A6),
                "Pond5" to Color(0xFF565D75), "Freepik" to Color(0xFFB8BDC9),
                "Vecteezy" to Color(0xFF3E4356), "iStock" to Color(0xFFD6D9E0)
            )
            FlowRow(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                legend.forEach { (name, col) ->
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                        Box(Modifier.size(7.dp).clip(CircleShape).background(col))
                        Text(name, color = palette.muted, fontSize = 11.5.sp)
                    }
                }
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
    Text("SEO $score% · ${keywords.size} kw", color = col, fontSize = 10.sp, fontWeight = FontWeight.Medium)
}

@Composable
fun StatusPill(status: String, palette: HubPalette) {
    val col = when (status.lowercase()) {
        "submitted" -> palette.green
        "failed" -> palette.red
        "partial_failed", "processing" -> palette.warn
        else -> palette.muted
    }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        Box(Modifier.size(6.dp).clip(CircleShape).background(col))
        Text(status.uppercase(), color = col, fontSize = 9.sp, fontWeight = FontWeight.Medium)
    }
}

data class NavTab(val id: String, val label: String, val icon: ImageVector)

// v3.0.36 monu FloatingNav order adapted: Home Earn Upload Plan Matrix GitHub VPN (Filled icons)
val HUB_TABS = listOf(
    NavTab("home", "Home", Icons.Filled.Home),
    NavTab("earnings", "Earn", Icons.Filled.Payments),
    NavTab("queue", "Upload", Icons.Filled.CloudUpload),
    NavTab("schedule", "Plan", Icons.Filled.CalendarMonth),
    NavTab("matrix", "Matrix", Icons.Filled.Hub),
    NavTab("control", "GitHub", Icons.Filled.Code),
    NavTab("vpn", "VPN", Icons.Filled.VpnKey),
    NavTab("notifications", "Alerts", Icons.Filled.Notifications),
)

@Composable
fun FloatingPillNavBar(
    selectedTab: String,
    palette: HubPalette,
    onSelect: (String) -> Unit
) {
    // v3.0.36 monu FloatingNav: 7 items, horizontal scroll, Filled icons,
    // AnimatedVisibility label expands into capsule, auto-scrolls to selected.
    val scrollState = rememberScrollState()
    val density = LocalDensity.current
    LaunchedEffect(selectedTab) {
        val idx = HUB_TABS.indexOfFirst { it.id == selectedTab }.coerceAtLeast(0)
        val target = with(density) { (idx * 64).dp.roundToPx() }
        scrollState.animateScrollTo(target.coerceIn(0, scrollState.maxValue))
    }
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .navigationBarsPadding()
            .padding(start = 14.dp, end = 14.dp, top = 6.dp, bottom = 12.dp)
    ) {
        Surface(
            shape = CircleShape,
            color = (if (palette.isDark) Color(0xFF282136) else Color(0xFFE2E8F0)).copy(alpha = 0.82f),
            border = androidx.compose.foundation.BorderStroke(1.dp, palette.text.copy(alpha = 0.09f)),
            tonalElevation = 0.dp,
            shadowElevation = 18.dp,
            modifier = Modifier.fillMaxWidth()
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(scrollState)
                    .padding(horizontal = 6.dp, vertical = 6.dp),
                horizontalArrangement = Arrangement.spacedBy(2.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                HUB_TABS.forEach { tab ->
                    val active = tab.id == selectedTab
                    val pillBg by animateColorAsState(
                        targetValue = if (active) Color(0xFF5A4BDA) else Color.Transparent,
                        animationSpec = tween(280), label = "navPillBg"
                    )
                    val fgCol by animateColorAsState(
                        targetValue = if (active) Color.White else palette.muted,
                        animationSpec = tween(280), label = "navFgCol"
                    )
                    val scale by animateFloatAsState(
                        targetValue = if (active) 1.08f else 0.92f,
                        animationSpec = spring(dampingRatio = Spring.DampingRatioMediumBouncy, stiffness = Spring.StiffnessLow),
                        label = "navScale"
                    )
                    Row(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(pillBg)
                            .clickable { onSelect(tab.id) }
                            .padding(horizontal = if (active) 12.dp else 10.dp, vertical = 9.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(tab.icon, contentDescription = tab.label, tint = fgCol, modifier = Modifier.size(21.dp).scale(scale))
                        AnimatedVisibility(
                            visible = active,
                            enter = expandHorizontally(animationSpec = tween(260)) + fadeIn(animationSpec = tween(260)),
                            exit = shrinkHorizontally(animationSpec = tween(200)) + fadeOut(animationSpec = tween(150))
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Spacer(Modifier.width(7.dp))
                                Text(tab.label, color = Color.White, fontSize = 11.5.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                            }
                        }
                    }
                }
            }
        }
    }
}
