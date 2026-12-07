package com.stockcontentstudio.app

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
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
    val red: Color,
    val heroStart: Color,
    val heroEnd: Color,
    val isDark: Boolean
)

fun hubPalette(dark: Boolean): HubPalette = if (dark) {
    HubPalette(
        bg = Color(0xFF070709),
        card = Color(0xFF111115),
        cardAlt = Color(0xFF18181E),
        inputBg = Color(0xFF16161C),
        border = Color(0xFF26262F),
        text = Color(0xFFF6F6F9),
        muted = Color(0xFF9A9AA8),
        gold = Color(0xFFFFC928),
        goldDeep = Color(0xFFF59E0B),
        goldSoft = Color(0x22FFC928),
        green = Color(0xFF10B981),
        red = Color(0xFFEF4444),
        heroStart = Color(0xFF171309),
        heroEnd = Color(0xFF0C0C10),
        isDark = true
    )
} else {
    HubPalette(
        bg = Color(0xFFFFFDF5),
        card = Color(0xFFFFFFFF),
        cardAlt = Color(0xFFFFF8E3),
        inputBg = Color(0xFFFFFBF0),
        border = Color(0xFFF0E4C4),
        text = Color(0xFF18150E),
        muted = Color(0xFF6B6352),
        gold = Color(0xFFF5B800),
        goldDeep = Color(0xFFD98E00),
        goldSoft = Color(0x26F5B800),
        green = Color(0xFF059669),
        red = Color(0xFFDC2626),
        heroStart = Color(0xFF1C170A),
        heroEnd = Color(0xFF2E240D),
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
            .border(1.dp, Color(0x55FFC928), RoundedCornerShape(10.dp)),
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
            .then(if (!palette.isDark) Modifier.shadow(2.dp, RoundedCornerShape(18.dp), ambientColor = Color(0x18B48300), spotColor = Color(0x18B48300)) else Modifier)
            .clip(RoundedCornerShape(18.dp))
            .background(palette.card)
            .border(1.dp, palette.border, RoundedCornerShape(18.dp))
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
    onAction: (() -> Unit)? = null
) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(bottom = 10.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(title, color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (actionText != null && onAction != null) {
            Text(
                text = actionText,
                color = palette.gold,
                fontWeight = FontWeight.ExtraBold,
                fontSize = 12.sp,
                modifier = Modifier.clip(RoundedCornerShape(8.dp)).clickable { onAction() }.padding(horizontal = 6.dp, vertical = 2.dp)
            )
        } else if (badge != null) {
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(999.dp))
                    .background(palette.goldSoft)
                    .border(1.dp, palette.gold.copy(alpha = 0.35f), RoundedCornerShape(999.dp))
                    .padding(horizontal = 9.dp, vertical = 3.dp)
            ) {
                Text(badge, color = palette.gold, fontSize = 10.sp, fontWeight = FontWeight.ExtraBold)
            }
        }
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
        !enabled -> palette.cardAlt.copy(alpha = 0.55f)
        selected -> accent.copy(alpha = if (palette.isDark) 0.22f else 0.18f)
        else -> palette.cardAlt
    }
    val bd = when {
        !enabled -> palette.border.copy(alpha = 0.5f)
        selected -> accent.copy(alpha = 0.7f)
        else -> palette.border
    }
    val fg = when {
        !enabled -> palette.muted.copy(alpha = 0.6f)
        selected -> if (accent == palette.gold && !palette.isDark) Color(0xFF7A5200) else palette.text
        else -> palette.muted
    }
    Row(
        modifier = Modifier
            .clip(RoundedCornerShape(999.dp))
            .background(bg)
            .border(1.dp, bd, RoundedCornerShape(999.dp))
            .clickable(enabled = enabled) { onClick() }
            .padding(horizontal = 11.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        if (dotColor != null) {
            Box(Modifier.size(8.dp).clip(CircleShape).background(dotColor))
        }
        Text(label, color = fg, fontSize = 11.5.sp, fontWeight = if (selected) FontWeight.ExtraBold else FontWeight.SemiBold, maxLines = 1)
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
    val brush = if (greenStyle) {
        Brush.horizontalGradient(listOf(Color(0xFF10B981), Color(0xFF059669)))
    } else {
        Brush.horizontalGradient(listOf(Color(0xFFFFD13B), Color(0xFFF5A600)))
    }
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(13.dp))
            .background(if (enabled) brush else Brush.horizontalGradient(listOf(palette.border, palette.border)))
            .clickable(enabled = enabled) { onClick() }
            .padding(horizontal = 14.dp, vertical = 11.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = text,
            color = if (!enabled) palette.muted else (if (greenStyle) Color.White else Color(0xFF141108)),
            fontWeight = FontWeight.ExtraBold,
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
            .clip(RoundedCornerShape(13.dp))
            .background(if (danger) palette.red.copy(alpha = 0.12f) else palette.cardAlt)
            .border(1.dp, if (danger) palette.red.copy(alpha = 0.4f) else palette.border, RoundedCornerShape(13.dp))
            .clickable(enabled = enabled) { onClick() }
            .padding(horizontal = 13.dp, vertical = 10.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(text = text, color = if (enabled) col else palette.muted, fontWeight = FontWeight.Bold, fontSize = 12.5.sp, maxLines = 1)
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
        Text(label.uppercase(), color = palette.muted, fontSize = 10.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.padding(start = 2.dp, bottom = 4.dp))
        OutlinedTextField(
            value = value,
            onValueChange = onValueChange,
            placeholder = if (placeholder.isNotBlank()) ({ Text(placeholder, color = palette.muted.copy(alpha = 0.7f), fontSize = 12.5.sp) }) else null,
            singleLine = maxLines == 1,
            minLines = minLines,
            maxLines = maxLines,
            visualTransformation = if (password) PasswordVisualTransformation() else VisualTransformation.None,
            shape = RoundedCornerShape(12.dp),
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
    Canvas(modifier = Modifier.size(sizeDp.dp)) {
        val sx = size.width / 24f
        val sy = size.height / 24f
        fun px(x: Float) = x * sx
        fun py(y: Float) = y * sy

        val bg = when (platform.id.lowercase()) {
            "adobe" -> Color(0xFF00005B)
            "shutterstock" -> Color(0xFFEE2B24)
            "pond5" -> Color(0xFF7C3AED)
            "freepik" -> Color(0xFF1273EB)
            "vecteezy" -> Color(0xFFFF7900)
            "istock" -> Color(0xFF00875A)
            else -> platform.color
        }
        drawRoundRect(
            color = bg,
            topLeft = Offset.Zero,
            size = size,
            cornerRadius = CornerRadius(px(6f), py(6f))
        )
        val fg = if (platform.id.lowercase() == "adobe") Color(0xFFFF3366) else Color.White

        when (platform.id.lowercase()) {
            "adobe" -> {
                val p1 = androidx.compose.ui.graphics.Path().apply {
                    moveTo(px(5.5f), py(18.5f))
                    lineTo(px(10.3f), py(6.5f))
                    lineTo(px(13.7f), py(6.5f))
                    lineTo(px(18.5f), py(18.5f))
                    lineTo(px(15.3f), py(18.5f))
                    lineTo(px(12.0f), py(10.2f))
                    lineTo(px(8.7f), py(18.5f))
                    close()
                }
                val p2 = androidx.compose.ui.graphics.Path().apply {
                    moveTo(px(10.4f), py(14.8f))
                    lineTo(px(13.6f), py(14.8f))
                    lineTo(px(14.5f), py(17.2f))
                    lineTo(px(9.5f), py(17.2f))
                    close()
                }
                drawPath(p1, fg)
                drawPath(p2, fg)
            }
            "shutterstock" -> {
                val p1 = androidx.compose.ui.graphics.Path().apply {
                    moveTo(px(6.5f), py(11.5f))
                    lineTo(px(6.5f), py(8.5f))
                    cubicTo(px(6.5f), py(7.4f), px(7.4f), py(6.5f), px(8.5f), py(6.5f))
                    lineTo(px(11.5f), py(6.5f))
                    lineTo(px(11.5f), py(9.0f))
                    lineTo(px(9.0f), py(9.0f))
                    lineTo(px(9.0f), py(11.5f))
                    close()
                }
                val p2 = androidx.compose.ui.graphics.Path().apply {
                    moveTo(px(17.5f), py(12.5f))
                    lineTo(px(17.5f), py(15.5f))
                    cubicTo(px(17.5f), py(16.6f), px(16.6f), py(17.5f), px(15.5f), py(17.5f))
                    lineTo(px(12.5f), py(17.5f))
                    lineTo(px(12.5f), py(15.0f))
                    lineTo(px(15.0f), py(15.0f))
                    lineTo(px(15.0f), py(12.5f))
                    close()
                }
                drawPath(p1, fg)
                drawPath(p2, fg)
            }
            "pond5" -> {
                val p = androidx.compose.ui.graphics.Path().apply {
                    moveTo(px(7.5f), py(7.0f))
                    lineTo(px(16.5f), py(7.0f))
                    lineTo(px(16.5f), py(9.6f))
                    lineTo(px(10.3f), py(9.6f))
                    lineTo(px(10.3f), py(11.2f))
                    lineTo(px(14.2f), py(11.2f))
                    cubicTo(px(16.1f), py(11.2f), px(17.3f), py(12.4f), px(17.3f), py(14.2f))
                    cubicTo(px(17.3f), py(16.1f), px(15.9f), py(17.4f), px(13.7f), py(17.4f))
                    lineTo(px(7.5f), py(17.4f))
                    lineTo(px(7.5f), py(14.8f))
                    lineTo(px(13.3f), py(14.8f))
                    cubicTo(px(14.1f), py(14.8f), px(14.6f), py(14.4f), px(14.6f), py(13.8f))
                    cubicTo(px(14.6f), py(13.2f), px(14.1f), py(12.8f), px(13.3f), py(12.8f))
                    lineTo(px(7.5f), py(12.8f))
                    close()
                }
                drawPath(p, fg)
            }
            "freepik" -> {
                val p1 = androidx.compose.ui.graphics.Path().apply {
                    moveTo(px(5.5f), py(15.5f))
                    lineTo(px(7.2f), py(9.2f))
                    lineTo(px(10.5f), py(12.0f))
                    lineTo(px(12.0f), py(7.5f))
                    lineTo(px(13.5f), py(12.0f))
                    lineTo(px(16.8f), py(9.2f))
                    lineTo(px(18.5f), py(15.5f))
                    close()
                }
                val p2 = androidx.compose.ui.graphics.Path().apply {
                    moveTo(px(6.5f), py(17.0f))
                    lineTo(px(17.5f), py(17.0f))
                    lineTo(px(17.5f), py(18.6f))
                    lineTo(px(6.5f), py(18.6f))
                    close()
                }
                drawPath(p1, fg)
                drawPath(p2, fg)
            }
            "vecteezy" -> {
                val p = androidx.compose.ui.graphics.Path().apply {
                    moveTo(px(6.2f), py(7.2f))
                    lineTo(px(9.3f), py(7.2f))
                    lineTo(px(12.0f), py(14.4f))
                    lineTo(px(14.7f), py(7.2f))
                    lineTo(px(17.8f), py(7.2f))
                    lineTo(px(13.4f), py(17.6f))
                    lineTo(px(10.6f), py(17.6f))
                    close()
                }
                drawPath(p, fg)
            }
            "istock" -> {
                drawCircle(color = fg, radius = px(1.4f), center = Offset(px(8.0f), py(7.5f)))
                drawRoundRect(
                    color = fg,
                    topLeft = Offset(px(6.8f), py(10.2f)),
                    size = Size(px(2.4f), py(7.4f)),
                    cornerRadius = CornerRadius(px(1.0f), py(1.0f))
                )
                val p = androidx.compose.ui.graphics.Path().apply {
                    moveTo(px(12.2f), py(15.2f))
                    cubicTo(px(12.7f), py(15.9f), px(13.7f), py(16.3f), px(14.8f), py(16.3f))
                    cubicTo(px(15.9f), py(16.3f), px(16.6f), py(15.8f), px(16.6f), py(15.1f))
                    cubicTo(px(16.6f), py(14.4f), px(15.9f), py(14.1f), px(14.4f), py(13.8f))
                    cubicTo(px(12.6f), py(13.4f), px(11.4f), py(12.6f), px(11.4f), py(11.1f))
                    cubicTo(px(11.4f), py(9.5f), px(12.9f), py(8.5f), px(14.8f), py(8.5f))
                    cubicTo(px(16.4f), py(8.5f), px(17.6f), py(9.1f), px(18.3f), py(10.0f))
                    lineTo(px(16.9f), py(11.2f))
                    cubicTo(px(16.4f), py(10.6f), px(15.6f), py(10.3f), px(14.7f), py(10.3f))
                    cubicTo(px(13.8f), py(10.3f), px(13.3f), py(10.7f), px(13.3f), py(11.2f))
                    cubicTo(px(13.3f), py(11.8f), px(13.9f), py(12.1f), px(15.4f), py(12.4f))
                    cubicTo(px(17.3f), py(12.8f), px(18.6f), py(13.5f), px(18.6f), py(15.1f))
                    cubicTo(px(18.6f), py(16.9f), px(17.0f), py(18.0f), px(14.7f), py(18.0f))
                    cubicTo(px(13.0f), py(18.0f), px(11.6f), py(17.3f), px(10.8f), py(16.2f))
                    close()
                }
                drawPath(p, fg)
            }
        }
    }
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
        selected -> palette.goldSoft
        else -> palette.cardAlt
    }
    val bd = when {
        !enabled -> palette.border.copy(alpha = 0.55f)
        selected -> palette.gold
        else -> palette.border
    }
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(13.dp))
            .background(bg)
            .border(1.dp, bd, RoundedCornerShape(13.dp))
            .clickable(enabled = enabled) { onClick() }
            .padding(10.dp)
    ) {
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                PlatformBadgeIcon(platform, 20)
                Text(platform.name, color = if (enabled) palette.text else palette.muted, fontSize = 12.sp, fontWeight = FontWeight.ExtraBold, maxLines = 1)
            }
            Text(if (!enabled) "🔒" else if (selected) "✓" else "○", color = if (selected) palette.gold else palette.muted, fontSize = 12.sp, fontWeight = FontWeight.Black)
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
                drawArc(Color(0x28FFC928), 0f, 360f, false, Offset(pad1, pad1), Size(size.width - pad1 * 2, size.height - pad1 * 2), style = Stroke(3.dp.toPx()))
                drawArc(gold, -90f, secSweep.coerceAtLeast(8f), false, Offset(pad1, pad1), Size(size.width - pad1 * 2, size.height - pad1 * 2), style = Stroke(3.dp.toPx(), cap = StrokeCap.Round))
                drawArc(Color(0x22FFFFFF), 0f, 360f, false, Offset(pad2, pad2), Size(size.width - pad2 * 2, size.height - pad2 * 2), style = Stroke(2.dp.toPx()))
                drawArc(Color(0xFFFFE082), -90f, minSweep.coerceAtLeast(10f), false, Offset(pad2, pad2), Size(size.width - pad2 * 2, size.height - pad2 * 2), style = Stroke(2.dp.toPx(), cap = StrokeCap.Round))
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
                        drawRoundRect(col, Offset(x, curBottom - segH), Size(barW, segH), CornerRadius(4f, 4f))
                        curBottom -= segH
                    }
                }
            }
        }
        Spacer(Modifier.height(6.dp))
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            pts.forEach { pt -> Text(pt.label.take(6), color = palette.muted, fontSize = 9.sp) }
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
            .background(Brush.verticalGradient(listOf(Color.Transparent, palette.bg.copy(alpha = 0.96f), palette.bg)))
            .navigationBarsPadding()
            .padding(horizontal = 14.dp, vertical = 10.dp),
        contentAlignment = Alignment.Center
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(28.dp))
                .background(if (palette.isDark) Color(0xFF15151B) else Color(0xFF18150E))
                .border(1.dp, Color(0x44FFC928), RoundedCornerShape(28.dp))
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
                    Icon(tab.icon, contentDescription = tab.label, tint = if (active) Color.Black else Color(0xFFB5B5C0), modifier = Modifier.size(19.dp))
                    Text(tab.label, color = if (active) Color.Black else Color(0xFFB5B5C0), fontSize = 9.sp, fontWeight = if (active) FontWeight.ExtraBold else FontWeight.Medium)
                }
            }
        }
    }
}
