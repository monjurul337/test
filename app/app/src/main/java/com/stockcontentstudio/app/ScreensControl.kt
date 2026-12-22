package com.stockcontentstudio.app

import android.content.Intent
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.*

private data class MicrostockSeason(
    val month: Int,
    val day: Int,
    val icon: String,
    val name: String,
    val tips: String
)

private val MICROSTOCK_SEASONS = listOf(
    MicrostockSeason(1, 1, "🎆", "New Year", "Fireworks, 2027 banners, resolution vectors"),
    MicrostockSeason(2, 14, "❤️", "Valentine's Day", "Love cards, hearts, romantic vectors & video"),
    MicrostockSeason(3, 8, "💐", "Women's Day", "Floral portraits, empowerment illustrations"),
    MicrostockSeason(3, 20, "🌙", "Ramadan / Eid Season", "Islamic lanterns, crescent, Eid Mubarak cards"),
    MicrostockSeason(4, 14, "🌸", "Spring & Pohela Boishakh", "Spring blossoms, festive patterns & pastel UI"),
    MicrostockSeason(5, 10, "🌷", "Mother's Day", "Greeting cards, family, floral templates"),
    MicrostockSeason(6, 21, "☀️", "Summer & Travel", "Beach backgrounds, summer sale flyers"),
    MicrostockSeason(8, 15, "🎒", "Back to School", "Education icons, stationery, study vectors"),
    MicrostockSeason(10, 31, "🎃", "Halloween", "Spooky posters, pumpkins, dark motion loops"),
    MicrostockSeason(11, 27, "🏷️", "Black Friday & Cyber Monday", "Sale badges, 3D discount banners, promos"),
    MicrostockSeason(12, 25, "🎄", "Christmas", "Holiday cards, winter snow, gold tree posters")
)

private fun parseHHmm(raw: String, fallbackH: Int = 10, fallbackM: Int = 0): Pair<Int, Int> {
    val parts = raw.trim().split(":")
    val h = parts.getOrNull(0)?.toIntOrNull()?.coerceIn(0, 23) ?: fallbackH
    val m = parts.getOrNull(1)?.toIntOrNull()?.coerceIn(0, 59) ?: fallbackM
    return h to m
}

private fun format12hBdt(h: Int, m: Int): String {
    val ampm = if (h >= 12) "PM" else "AM"
    val h12 = when {
        h == 0 -> 12
        h > 12 -> h - 12
        else -> h
    }
    return String.format(Locale.US, "%d:%02d %s BDT", h12, m, ampm)
}

private fun formatCountdownDhms(diffSec: Long): String {
    if (diffSec <= 0L) return "Run window reached"
    val d = diffSec / 86400L
    val h = (diffSec % 86400L) / 3600L
    val m = (diffSec % 3600L) / 60L
    val s = diffSec % 60L
    return if (d > 0L) {
        String.format(Locale.US, "%dd · %02dh · %02dm · %02ds", d, h, m, s)
    } else {
        String.format(Locale.US, "%02dh · %02dm · %02ds", h, m, s)
    }
}


@Composable
private fun HubTimePickerButton(label: String, hhmm: String, palette: HubPalette, modifier: Modifier = Modifier, onPick: (String) -> Unit) {
    val ctx = LocalContext.current
    val (h, m) = parseHHmm(hhmm)
    Column(modifier = modifier) {
        Text(label, color = palette.muted, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(4.dp))
        Box(
            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                .background(palette.cardAlt).border(1.dp, palette.border, RoundedCornerShape(10.dp))
                .clickable {
                    android.app.TimePickerDialog(ctx, { _, ph, pm ->
                        onPick(String.format(Locale.US, "%02d:%02d", ph, pm))
                    }, h, m, false).show()
                }.padding(horizontal = 10.dp, vertical = 12.dp)
        ) {
            Text("⏰ ${format12hBdt(h, m)}", color = palette.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
        }
    }
}

@Composable
fun ScheduleTab(
    palette: HubPalette,
    settings: AppSettings,
    scheduleEnabled: Boolean,
    scheduleMode: String = "exact",
    scheduleTime: String,
    scheduleWinStart: String = "09:00",
    scheduleWinEnd: String = "14:00",
    dailyLimit: Int,
    queueItems: List<QueueItem>,
    onSave: (Boolean, String, String, String, String, Int) -> Unit,
    onRefresh: () -> Unit = {},
    onNotify: (String) -> Unit = {},
    onQueueForDate: (String) -> Unit = {},
    onOpenQueueItem: (String) -> Unit = {}
) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val pendingList = remember(queueItems) {
        queueItems.filter { val st = it.status.lowercase(); st != "submitted" && st != "completed" }
    }
    val pendingCount = pendingList.size
    var enabled by remember(scheduleEnabled) { mutableStateOf(scheduleEnabled) }
    var sMode by remember(scheduleMode) { mutableStateOf(scheduleMode) }
    var timeTxt by remember(scheduleTime) { mutableStateOf(scheduleTime) }
    var winStartTxt by remember(scheduleWinStart) { mutableStateOf(scheduleWinStart) }
    var winEndTxt by remember(scheduleWinEnd) { mutableStateOf(scheduleWinEnd) }
    var limitTxt by remember(dailyLimit) { mutableStateOf(dailyLimit.toString()) }
    var rangeDays by remember { mutableIntStateOf(6) }
    var dayOffset by remember { mutableIntStateOf(0) }
    var busySlotId by remember { mutableStateOf<String?>(null) }

    // Live 1-second ticker matching Web Panel countdown
    var nowMs by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(1000L)
            nowMs = System.currentTimeMillis()
        }
    }

    val tz = remember { TimeZone.getTimeZone("Asia/Dhaka") }
    val dateFmt = remember { SimpleDateFormat("EEE, MMM d", Locale.US).apply { timeZone = tz } }
    val isoFmt = remember { SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { timeZone = tz } }
    var selectedDayIso by remember { mutableStateOf(isoFmt.format(Calendar.getInstance(tz).time)) }
    val effectiveRunHHmm = remember(sMode, timeTxt, winStartTxt) {
        if (sMode == "random") winStartTxt.trim().ifBlank { "09:00" } else timeTxt.trim().ifBlank { "10:00" }
    }
    val (runH, runM) = remember(effectiveRunHHmm) { parseHHmm(effectiveRunHHmm) }
    val run12hLabel = remember(runH, runM) { format12hBdt(runH, runM) }

    val startCal = remember(dayOffset) { Calendar.getInstance(tz).apply { add(Calendar.DAY_OF_MONTH, dayOffset) } }
    val endCal = remember(dayOffset, rangeDays) { Calendar.getInstance(tz).apply { add(Calendar.DAY_OF_MONTH, dayOffset + rangeDays - 1) } }
    val rangeLabel = "${dateFmt.format(startCal.time)} – ${dateFmt.format(endCal.time)} · $run12hLabel"

    // Top-3 upcoming seasonal microstock events (sorted by daysLeft from today in Dhaka)
    val upcomingSeasons = remember(nowMs / 60000L) {
        val today = Calendar.getInstance(tz).apply {
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }
        val curYear = today.get(Calendar.YEAR)
        MICROSTOCK_SEASONS.map { ev ->
            val evCal = Calendar.getInstance(tz).apply {
                set(curYear, ev.month - 1, ev.day, 0, 0, 0)
                set(Calendar.MILLISECOND, 0)
            }
            if (evCal.timeInMillis < today.timeInMillis) {
                evCal.add(Calendar.YEAR, 1)
            }
            val daysLeft = ((evCal.timeInMillis - today.timeInMillis) / 86400000L).toInt().coerceAtLeast(0)
            ev to daysLeft
        }.sortedBy { it.second }.take(3)
    }

    val perDay = (limitTxt.toIntOrNull() ?: dailyLimit).coerceIn(1, 30)
    val byDate = remember(pendingList) {
        val m = mutableMapOf<String, MutableList<QueueItem>>()
        pendingList.forEach { qi ->
            val sd = qi.scheduledDate.trim().take(10)
            if (sd.length == 10) m.getOrPut(sd) { mutableListOf() }.add(qi)
        }
        m
    }
    val autoPool = remember(pendingList) {
        pendingList.filter { it.scheduledDate.trim().length < 10 }.sortedByDescending { it.pinned }
    }
    val dayBatches = remember(dayOffset, rangeDays, perDay, byDate, autoPool) {
        val res = mutableMapOf<String, List<QueueItem>>()
        var cur = 0
        for (d in 0 until maxOf(dayOffset + rangeDays, rangeDays)) {
            val dc = Calendar.getInstance(tz).apply { add(Calendar.DAY_OF_MONTH, d) }
            val dk = isoFmt.format(dc.time)
            val list = (byDate[dk] ?: emptyList()).toMutableList()
            while (list.size < perDay && cur < autoPool.size) {
                list.add(autoPool[cur++])
            }
            res[dk] = list
        }
        res
    }

    // Find the very first upcoming unpassed day that has at least 1 filled slot (for "Next Run" badge)
    val nextRunDayKey = remember(dayOffset, rangeDays, dayBatches, runH, runM, nowMs / 1000L) {
        var found: String? = null
        for (i in 0 until rangeDays) {
            val dayOff = dayOffset + i
            val dc = Calendar.getInstance(tz).apply {
                add(Calendar.DAY_OF_MONTH, dayOff)
                set(Calendar.HOUR_OF_DAY, runH); set(Calendar.MINUTE, runM); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
            }
            val dk = isoFmt.format(dc.time)
            val batch = dayBatches[dk] ?: emptyList()
            if (dc.timeInMillis > nowMs && batch.isNotEmpty()) {
                found = dk
                break
            }
        }
        found
    }

    LazyColumn(
        contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        // 1. Auto-Schedule Control Card (Dhaka)
        item {
            HubCard(palette = palette) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("⏰ Auto-Schedule (Dhaka)", color = palette.text, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                        Text(
                            "$pendingCount pending · ${if (enabled) "ON" else "OFF"} · ${if (sMode == "random") "Window $winStartTxt–$winEndTxt" else run12hLabel}",
                            color = palette.muted,
                            fontSize = 11.sp
                        )
                    }
                    Switch(checked = enabled, onCheckedChange = { enabled = it })
                }
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubPill("🎯 Exact Time", sMode == "exact", palette) { sMode = "exact" }
                    HubPill("🎲 Window Random", sMode == "random", palette) { sMode = "random" }
                }
                Spacer(Modifier.height(8.dp))
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.Bottom
                ) {
                    if (sMode == "exact") {
                        HubTimePickerButton("Exact Time (Dhaka)", timeTxt, palette, Modifier.weight(1f)) { timeTxt = it }
                    } else {
                        HubTimePickerButton("Start (Dhaka)", winStartTxt, palette, Modifier.weight(1f)) { winStartTxt = it }
                        HubTimePickerButton("End (Dhaka)", winEndTxt, palette, Modifier.weight(1f)) { winEndTxt = it }
                    }
                    HubInput(limitTxt, { limitTxt = it.filter { ch -> ch.isDigit() } }, "Limit/Day", palette, placeholder = "5", modifier = Modifier.weight(0.8f))
                    HubGoldButton("Save", palette) {
                        onSave(
                            enabled,
                            sMode,
                            timeTxt.trim().ifBlank { "10:00" },
                            winStartTxt.trim().ifBlank { "09:00" },
                            winEndTxt.trim().ifBlank { "14:00" },
                            (limitTxt.toIntOrNull() ?: 5).coerceIn(1, 30)
                        )
                    }
                }
            }
        }

        // 2. Dynamic 11-Event Microstock Seasonal Radar (Top 3 Upcoming)
        item {
            HubCard(palette = palette) {
                HubSectionHeader("🎯 Seasonal Microstock Radar", badge = "45d Early Rule", palette = palette)
                Spacer(Modifier.height(6.dp))
                upcomingSeasons.forEach { (ev, daysLeft) ->
                    val hot = daysLeft <= 60
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 3.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(if (hot) palette.goldSoft else palette.cardAlt)
                            .border(1.dp, if (hot) palette.gold.copy(alpha = 0.65f) else palette.border, RoundedCornerShape(10.dp))
                            .padding(horizontal = 10.dp, vertical = 7.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(modifier = Modifier.weight(1f).padding(end = 8.dp)) {
                            Text(
                                "${ev.icon} ${ev.name}",
                                color = palette.text,
                                fontWeight = FontWeight.SemiBold,
                                fontSize = 12.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                ev.tips,
                                color = palette.muted,
                                fontSize = 10.5.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(8.dp))
                                .background(if (hot) palette.gold else palette.card)
                                .border(1.dp, if (hot) palette.gold else palette.border, RoundedCornerShape(8.dp))
                                .padding(horizontal = 8.dp, vertical = 3.dp)
                        ) {
                            Text(
                                if (hot) "🔥 Upload Now (${daysLeft}d)" else "In ${daysLeft}d",
                                color = if (hot) (if (palette.isDark) Color(0xFF0E0F14) else Color.White) else palette.muted,
                                fontSize = 10.sp,
                                fontWeight = FontWeight.SemiBold
                            )
                        }
                    }
                }
            }
        }

        // 3. Schedule Calendar Card (Navigation + Day Cards + Live Countdown + Reschedule/Unpin + Open Slot)
        item {
            HubCard(palette = palette) {
                HubSectionHeader("📅 Schedule Calendar", badge = "$pendingCount pending", palette = palette)
                Text(rangeLabel, color = palette.muted, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                Spacer(Modifier.height(6.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubPill("<", false, palette) { dayOffset = (dayOffset - rangeDays).coerceAtLeast(0) }
                    HubPill("Today", dayOffset == 0, palette) { dayOffset = 0 }
                    HubPill(">", false, palette) { dayOffset += rangeDays }
                    HubPill("📅 Jump", false, palette) {
                        val init = Calendar.getInstance(tz).apply { add(Calendar.DAY_OF_MONTH, dayOffset) }
                        android.app.DatePickerDialog(
                            ctx,
                            { _, y, m, d ->
                                val base = Calendar.getInstance(tz).apply {
                                    set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
                                }
                                val tgt = Calendar.getInstance(tz).apply {
                                    set(y, m, d, 0, 0, 0); set(Calendar.MILLISECOND, 0)
                                }
                                val diff = ((tgt.timeInMillis - base.timeInMillis) / 86400000L).toInt()
                                dayOffset = diff.coerceAtLeast(0)
                            },
                            init.get(Calendar.YEAR),
                            init.get(Calendar.MONTH),
                            init.get(Calendar.DAY_OF_MONTH)
                        ).show()
                    }
                    listOf(3, 6, 9, 14).forEach { d ->
                        HubPill("${d}D", rangeDays == d, palette) { rangeDays = d }
                    }
                }
                Spacer(Modifier.height(10.dp))

                for (i in 0 until rangeDays) {
                    val dayOff = dayOffset + i
                    val dayCal = Calendar.getInstance(tz).apply { add(Calendar.DAY_OF_MONTH, dayOff) }
                    val dk = isoFmt.format(dayCal.time)
                    val batch = dayBatches[dk] ?: emptyList()
                    val dayNum = dayCal.get(Calendar.DAY_OF_MONTH)
                    val dayMonth = dayCal.get(Calendar.MONTH) + 1
                    val isToday = dayOff == 0

                    // Exact run timestamp for this day in Dhaka timezone
                    val runCal = Calendar.getInstance(tz).apply {
                        timeInMillis = dayCal.timeInMillis
                        set(Calendar.HOUR_OF_DAY, runH)
                        set(Calendar.MINUTE, runM)
                        set(Calendar.SECOND, 0)
                        set(Calendar.MILLISECOND, 0)
                    }
                    val diffSec = (runCal.timeInMillis - nowMs) / 1000L
                    val isPassed = diffSec <= 0L
                    val isNextRunDay = (dk == nextRunDayKey)
                    val countdownText = formatCountdownDhms(diffSec)

                    // Per-day Holiday / 45-day Early Upload Alert check
                    val dayMidnight = Calendar.getInstance(tz).apply {
                        timeInMillis = dayCal.timeInMillis
                        set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
                    }.timeInMillis
                    val curY = dayCal.get(Calendar.YEAR)
                    val dayEventAlert: Pair<String, Boolean>? = MICROSTOCK_SEASONS.firstNotNullOfOrNull { ev ->
                        if (ev.month == dayMonth && ev.day == dayNum) {
                            "${ev.icon} ${ev.name} · Event Day" to false
                        } else {
                            val evCal = Calendar.getInstance(tz).apply {
                                set(curY, ev.month - 1, ev.day, 0, 0, 0); set(Calendar.MILLISECOND, 0)
                            }
                            if (evCal.timeInMillis < dayMidnight) evCal.add(Calendar.YEAR, 1)
                            val deltaDays = (evCal.timeInMillis - dayMidnight) / 86400000L
                            if (deltaDays == 45L) {
                                "🔥 Upload Now for ${ev.icon} ${ev.name} (45d early)" to true
                            } else null
                        }
                    }

                    val isSelectedDay = selectedDayIso == dk
                    val isElevated3d = isSelectedDay || isToday || isNextRunDay
                    val ledge3dColor = if (palette.isDark) Color(0xFF000000) else if (isElevated3d) Color(0xFFAEAEB2) else Color(0xFFE5E5EA)
                    val cardSurface3d = if (palette.isDark) {
                        if (isSelectedDay) Color(0xFF1A1812) else if (isToday || isNextRunDay) Color(0xFF161616) else Color(0xFF121212)
                    } else {
                        if (isElevated3d) Color(0xFFFFFFFF) else Color(0xFFFFFFFF)
                    }
                    val cardBorder3d = when {
                        isSelectedDay -> Color(0xFF5A4BDA)
                        isToday || isNextRunDay -> Color(0xFF5A4BDA).copy(alpha = 0.85f)
                        palette.isDark -> Color(0xFF282828)
                        else -> palette.border
                    }
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 5.dp)
                            .shadow(
                                elevation = 0.dp,
                                shape = RoundedCornerShape(24.dp),
                                ambientColor = if (isSelectedDay) Color(0xFF5A4BDA) else Color.Black,
                                spotColor = if (isSelectedDay) Color(0xFF5A4BDA) else Color.Black
                            )
                            .clip(RoundedCornerShape(24.dp))
                            .background(ledge3dColor)
                            .padding(bottom = 0.dp)
                    ) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(15.dp))
                            .background(cardSurface3d)
                            .border(
                                width = if (isSelectedDay) 2.dp else if (isElevated3d) 1.5.dp else 1.dp,
                                color = cardBorder3d,
                                shape = RoundedCornerShape(15.dp)
                            )
                    ) {
                        // Top 3D Bevel Accent Strip (matches Web .calendar-day-col::before)
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(0.dp)
                                .background(
                                    if (isElevated3d) Brush.horizontalGradient(listOf(Color(0xFF5A4BDA), Color(0xFF5A4BDA), Color(0xFF5A4BDA)))
                                    else Brush.horizontalGradient(listOf(Color.Transparent, if (palette.isDark) Color(0xFF3A3A3A) else Color(0xFFE5E5EA), Color.Transparent))
                                )
                        )
                        Column(modifier = Modifier.fillMaxWidth().padding(10.dp)) {
                        // Day Header Row (tap to select 3D focus)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { selectedDayIso = dk },
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(9.dp),
                                modifier = Modifier.weight(1f)
                            ) {
                                // 3D Raised Date Number Tile (.calendar-date-num)
                                Box(
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(if (palette.isDark) Color(0xFF000000) else Color(0xFFAEAEB2))
                                        .padding(bottom = 0.dp)
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(32.dp)
                                            .clip(RoundedCornerShape(9.dp))
                                            .background(if (isElevated3d) Color(0xFF5A4BDA) else if (palette.isDark) Color(0xFF1D1D1D) else palette.card)
                                            .border(1.dp, if (isElevated3d) Color(0xFF5A4BDA) else if (palette.isDark) Color(0xFF343434) else palette.border, RoundedCornerShape(9.dp)),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Text(
                                            "$dayNum",
                                            color = if (isElevated3d) Color.White else palette.text,
                                            fontWeight = FontWeight.SemiBold,
                                            fontSize = 13.sp
                                        )
                                    }
                                }
                                Column {
                                    Text(
                                        if (isToday) "${dateFmt.format(dayCal.time)} · TODAY" else dateFmt.format(dayCal.time),
                                        color = palette.text,
                                        fontWeight = FontWeight.SemiBold,
                                        fontSize = 12.sp
                                    )
                                    Text(
                                        "${if (isToday) "Today's Auto-Upload Batch" else "Daily Auto-Upload Batch"} · ${batch.size} / $perDay slots filled",
                                        color = palette.muted,
                                        fontSize = 10.sp
                                    )
                                }
                            }
                            // Live Countdown Pill
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(if (isPassed) palette.card else if (isNextRunDay) palette.gold else palette.card)
                                    .border(1.dp, if (isNextRunDay && !isPassed) palette.gold else palette.border, RoundedCornerShape(8.dp))
                                    .padding(horizontal = 8.dp, vertical = 3.dp)
                            ) {
                                Text(
                                    if (isPassed) "✓ Run window reached" else "⏱ $countdownText",
                                    color = if (isPassed) palette.muted else if (isNextRunDay) (if (palette.isDark) Color(0xFF0E0F14) else Color.White) else palette.gold,
                                    fontSize = 9.5.sp,
                                    fontWeight = FontWeight.SemiBold
                                )
                            }
                        }

                        // Per-Day Holiday / 45-Day Early Alert Banner
                        if (dayEventAlert != null) {
                            Spacer(Modifier.height(6.dp))
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(if (dayEventAlert.second) palette.gold.copy(alpha = 0.22f) else palette.green.copy(alpha = 0.16f))
                                    .border(1.dp, if (dayEventAlert.second) palette.gold else palette.green.copy(alpha = 0.6f), RoundedCornerShape(8.dp))
                                    .padding(horizontal = 9.dp, vertical = 5.dp)
                            ) {
                                Text(
                                    dayEventAlert.first,
                                    color = palette.text,
                                    fontSize = 10.5.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            }
                        }

                        Spacer(Modifier.height(7.dp))

                        // Slots List
                        val totalSlots = maxOf(minOf(perDay, 10), batch.size)
                        for (slot in 0 until totalSlots) {
                            val qi = batch.getOrNull(slot)
                            if (qi != null) {
                                val isPinnedSlot = qi.scheduledDate.trim().length >= 10 || qi.pinned
                                val isNextSlot = isNextRunDay && slot == 0 && !isPassed
                                val slotStatusLabel = when {
                                    isNextSlot -> "⚡ NEXT RUN"
                                    isPassed -> "✓ PASSED"
                                    isPinnedSlot -> "📌 PINNED"
                                    else -> "🕒 SCHEDULED"
                                }
                                val slotStatusBg = when {
                                    isNextSlot -> palette.gold
                                    isPassed -> palette.cardAlt
                                    isPinnedSlot -> palette.goldSoft
                                    else -> palette.green.copy(alpha = 0.16f)
                                }
                                val slotStatusFg = when {
                                    isNextSlot -> if (palette.isDark) Color(0xFF0E0F14) else Color.White
                                    isPassed -> palette.muted
                                    isPinnedSlot -> palette.gold
                                    else -> palette.green
                                }

                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(vertical = 3.5.dp)
                                        .clip(RoundedCornerShape(11.dp))
                                        .background(if (palette.isDark) Color(0xFF000000) else Color(0xFFE5E5EA))
                                        .padding(bottom = 0.dp)
                                ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(if (palette.isDark) Color(0xFF181818) else palette.card)
                                        .border(
                                            width = if (isNextSlot || isSelectedDay) 1.5.dp else 1.dp,
                                            color = if (isNextSlot || isPinnedSlot) Color(0xFF5A4BDA).copy(alpha = 0.85f) else if (palette.isDark) Color(0xFF2D2D2D) else palette.border,
                                            shape = RoundedCornerShape(10.dp)
                                        )
                                        .clickable { onOpenQueueItem(qi.id) }
                                        .padding(horizontal = 9.dp, vertical = 7.dp)
                                ) {
                                    // Row 1: Title + Status Badge
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text(
                                            "${if (isPinnedSlot) "📌 " else ""}#${slot + 1} · ${qi.title.ifBlank { qi.fileName }}",
                                            color = palette.text,
                                            fontSize = 11.5.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.weight(1f).padding(end = 6.dp)
                                        )
                                        Box(
                                            modifier = Modifier
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(slotStatusBg)
                                                .padding(horizontal = 7.dp, vertical = 2.dp)
                                        ) {
                                            Text(
                                                slotStatusLabel,
                                                color = slotStatusFg,
                                                fontSize = 9.sp,
                                                fontWeight = FontWeight.SemiBold
                                            )
                                        }
                                    }

                                    Spacer(Modifier.height(4.dp))

                                    // Row 2: Content Type + Target Platform Colored Dots + Time/Mode Meta
                                    FlowRow(
                                        horizontalArrangement = Arrangement.spacedBy(5.dp),
                                        verticalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .clip(RoundedCornerShape(6.dp))
                                                .background(palette.cardAlt)
                                                .border(1.dp, palette.border, RoundedCornerShape(6.dp))
                                                .padding(horizontal = 6.dp, vertical = 1.dp)
                                        ) {
                                            Text(
                                                qi.contentType.ifBlank { "FILE" },
                                                color = palette.text,
                                                fontSize = 9.sp,
                                                fontWeight = FontWeight.SemiBold
                                            )
                                        }
                                        val targetSet = qi.targets.map { it.lowercase() }.toSet()
                                        AppCatalog.platforms.filter { it.id in targetSet }.forEach { pl ->
                                            Row(
                                                modifier = Modifier
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .background(pl.color.copy(alpha = 0.14f))
                                                    .border(1.dp, pl.color.copy(alpha = 0.45f), RoundedCornerShape(8.dp))
                                                    .padding(horizontal = 5.dp, vertical = 1.dp),
                                                verticalAlignment = Alignment.CenterVertically,
                                                horizontalArrangement = Arrangement.spacedBy(3.dp)
                                            ) {
                                                PlatformBadgeIcon(pl, 14)
                                                Text(pl.shortCode, color = palette.text, fontSize = 8.5.sp, fontWeight = FontWeight.Bold)
                                            }
                                        }
                                        Text(
                                            "$run12hLabel · ${if (isPinnedSlot) "Pinned" else "Auto-slot"}",
                                            color = palette.muted,
                                            fontSize = 9.5.sp
                                        )
                                    }

                                    Spacer(Modifier.height(6.dp))

                                    // Row 3: Interactive Reschedule (DatePicker) & Unpin Actions
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        val isBusy = busySlotId == qi.id
                                        Box(
                                            modifier = Modifier
                                                .clip(RoundedCornerShape(8.dp))
                                                .background(palette.cardAlt)
                                                .border(1.dp, palette.border, RoundedCornerShape(8.dp))
                                                .clickable(enabled = !isBusy) {
                                                    android.app.DatePickerDialog(
                                                        ctx,
                                                        { _, y, m, d ->
                                                            val newIso = String.format(Locale.US, "%04d-%02d-%02d", y, m + 1, d)
                                                            val hhmm = String.format(Locale.US, "%02d:%02d", runH, runM)
                                                            busySlotId = qi.id
                                                            scope.launch {
                                                                val body = JSONObject().apply {
                                                                    put("scheduledDate", "${newIso}T${hhmm}:00+06:00")
                                                                    put("pinned", true)
                                                                    put("pinnedAt", System.currentTimeMillis())
                                                                }.toString()
                                                                val ok = ApiClient.fbPatch(settings, "${qi.queueNode}/${qi.id}", body)
                                                                busySlotId = null
                                                                if (ok) {
                                                                    onNotify("📅 Moved to $newIso ($run12hLabel)")
                                                                    onRefresh()
                                                                } else {
                                                                    onNotify("Failed to reschedule slot")
                                                                }
                                                            }
                                                        },
                                                        dayCal.get(Calendar.YEAR),
                                                        dayCal.get(Calendar.MONTH),
                                                        dayCal.get(Calendar.DAY_OF_MONTH)
                                                    ).show()
                                                }
                                                .padding(horizontal = 9.dp, vertical = 4.dp)
                                        ) {
                                            Text(
                                                if (isBusy) "Saving…" else "📅 Move / Reschedule",
                                                color = palette.text,
                                                fontSize = 10.sp,
                                                fontWeight = FontWeight.Bold
                                            )
                                        }

                                        if (isPinnedSlot) {
                                            Box(
                                                modifier = Modifier
                                                    .clip(RoundedCornerShape(8.dp))
                                                    .background(palette.red.copy(alpha = 0.12f))
                                                    .border(1.dp, palette.red.copy(alpha = 0.45f), RoundedCornerShape(8.dp))
                                                    .clickable(enabled = !isBusy) {
                                                        busySlotId = qi.id
                                                        scope.launch {
                                                            val body = JSONObject().apply {
                                                                put("scheduledDate", "")
                                                                put("pinned", false)
                                                                put("pinnedAt", JSONObject.NULL)
                                                            }.toString()
                                                            val ok = ApiClient.fbPatch(settings, "${qi.queueNode}/${qi.id}", body)
                                                            busySlotId = null
                                                            if (ok) {
                                                                onNotify("📌 Unpinned back to auto-queue")
                                                                onRefresh()
                                                            } else {
                                                                onNotify("Failed to unpin slot")
                                                            }
                                                        }
                                                    }
                                                    .padding(horizontal = 9.dp, vertical = 4.dp)
                                            ) {
                                                Text(
                                                    "✕ Unpin",
                                                    color = palette.red,
                                                    fontSize = 10.sp,
                                                    fontWeight = FontWeight.Bold
                                                )
                                            }
                                        }
                                    }
                                }
                                }
                            } else {
                                // Interactive Open Slot -> opens Queue tab to upload for this date
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(vertical = 2.dp)
                                        .clip(RoundedCornerShape(9.dp))
                                        .background(palette.card.copy(alpha = 0.65f))
                                        .border(1.dp, palette.border, RoundedCornerShape(9.dp))
                                        .clickable { onQueueForDate(dk) }
                                        .padding(horizontal = 10.dp, vertical = 7.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text(
                                        "+ SLOT #${slot + 1} · Add file for ${dateFmt.format(dayCal.time)}",
                                        color = palette.muted,
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        modifier = Modifier.weight(1f)
                                    )
                                    Text(
                                        "OPEN",
                                        color = palette.gold,
                                        fontSize = 9.5.sp,
                                        fontWeight = FontWeight.SemiBold
                                    )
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
fun VpnTab(
    palette: HubPalette,
    settings: AppSettings,
    vpnMode: String,
    vpnKeepProxy: Boolean,
    vpnProfiles: List<VpnProfileItem>,
    vpnConfigText: String,
    ovpnUser: String,
    ovpnPass: String,
    proxyServer: String,
    proxyUser: String,
    proxyPass: String,
    lastTest: VpnLastTest?,
    onSave: (String, Boolean, String, String, String, String, String, String, String) -> Unit,
    onActivateProfile: (VpnProfileItem) -> Unit,
    onDeleteProfile: (String) -> Unit,
    onTestVpn: () -> Unit
) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var mode by remember(vpnMode) { mutableStateOf(vpnMode) }
    var keepProxy by remember(vpnKeepProxy) { mutableStateOf(vpnKeepProxy) }
    var autoFailover by remember { mutableStateOf(true) }
    LaunchedEffect(settings.firebaseUrl) {
        runCatching {
            val raw = ApiClient.fbGet(settings, "dashboardSettings/vpn/autoFailover")?.trim()
            if (raw == "false") autoFailover = false
            else if (raw == "true") autoFailover = true
        }
    }
    var profName by remember { mutableStateOf("") }
    var cfg by remember(vpnConfigText) { mutableStateOf(vpnConfigText) }
    var oUsr by remember(ovpnUser) { mutableStateOf(ovpnUser) }
    var oPwd by remember(ovpnPass) { mutableStateOf(ovpnPass) }
    var pSrv by remember(proxyServer) { mutableStateOf(proxyServer) }
    var pUsr by remember(proxyUser) { mutableStateOf(proxyUser) }
    var pPwd by remember(proxyPass) { mutableStateOf(proxyPass) }
    var quickProxy by remember { mutableStateOf("") }

    val cfgPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            runCatching {
                val txt = ctx.contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() } ?: cfg
                cfg = txt
                if (txt.contains("[Interface]") || txt.contains("[Peer]")) mode = "wireguard"
                else if (txt.contains("remote ") || txt.contains("dev tun")) mode = "openvpn"
            }
        }
    }

    LazyColumn(
        contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            HubCard(palette = palette) {
                HubSectionHeader("🛡️ Profiles · ${mode.uppercase()}", badge = if (lastTest?.ok == true) "Connected" else "Ready", palette = palette)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("direct" to "Direct", "openvpn" to "OpenVPN", "wireguard" to "WireGuard", "proxy" to "Proxy").forEach { (id, lbl) ->
                        HubPill(lbl, mode == id, palette, onClick = { mode = id })
                    }
                    HubPill(if (keepProxy) "✓ Keep proxy inside VPN" else "Keep proxy inside VPN", keepProxy, palette) {
                        keepProxy = !keepProxy
                    }
                    HubPill(if (autoFailover) "✓ 🔄 Smart Auto-Failover" else "🔄 Smart Auto-Failover", autoFailover, palette) {
                        val next = !autoFailover
                        autoFailover = next
                        scope.launch {
                            ApiClient.fbPatch(settings, "dashboardSettings/vpn", """{"autoFailover":$next}""")
                        }
                    }
                }
                Spacer(Modifier.height(10.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubSecondaryButton("Save Mode", palette, modifier = Modifier.weight(1f)) {
                        onSave(mode, keepProxy, "", cfg, oUsr, oPwd, pSrv, pUsr, pPwd)
                    }
                    HubGoldButton("Test Active", palette, modifier = Modifier.weight(1f), onClick = onTestVpn)
                }
                if (vpnProfiles.isNotEmpty()) {
                    HorizontalDivider(modifier = Modifier.padding(vertical = 10.dp), color = palette.border)
                    vpnProfiles.forEach { prof ->
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(prof.name, color = palette.text, fontWeight = FontWeight.Bold, fontSize = 13.sp)
                                Text(prof.protocol.uppercase(), color = palette.muted, fontSize = 10.5.sp)
                            }
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                HubSecondaryButton("Activate", palette) { onActivateProfile(prof) }
                                HubSecondaryButton("×", palette, danger = true) { onDeleteProfile(prof.id) }
                            }
                        }
                    }
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("🧪 Live Test & Tunnel Status", badge = if (lastTest?.ok == true) "Connected" else "Idle", palette = palette)
                if (lastTest != null) {
                    Text("IP: ${lastTest.ip} (${lastTest.country.ifBlank { "Unknown" }})", color = palette.text, fontWeight = FontWeight.Bold, fontSize = 13.sp)
                    Text("Mode: ${lastTest.mode} · Tested: ${lastTest.testedAt.take(19)}", color = palette.muted, fontSize = 11.sp)
                } else {
                    Text("No VPN test recorded yet. Save a profile and tap Test Active.", color = palette.muted, fontSize = 12.sp)
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("📥 New Profile (.ovpn / WireGuard .conf)", badge = mode.uppercase(), palette = palette)
                HubInput(profName, { profName = it }, "Profile Name", palette, placeholder = "e.g. wg-BD-13 / Proton US")
                Spacer(Modifier.height(8.dp))
                HubSecondaryButton("📂 Browse .ovpn / .conf File", palette, modifier = Modifier.fillMaxWidth()) {
                    cfgPicker.launch(arrayOf("*/*"))
                }
                Spacer(Modifier.height(8.dp))
                HubInput(cfg, { txt ->
                    cfg = txt
                    if (txt.contains("[Interface]")) mode = "wireguard"
                    else if (txt.contains("remote ") || txt.contains("dev tun")) mode = "openvpn"
                }, "Paste WireGuard (.conf) or OpenVPN (.ovpn) config", palette, minLines = 5, maxLines = 10)
                Spacer(Modifier.height(8.dp))
                HubInput(oUsr, { oUsr = it }, "OpenVPN Username (optional)", palette)
                Spacer(Modifier.height(6.dp))
                HubInput(oPwd, { oPwd = it }, "OpenVPN Password (optional)", palette, password = true)
                Spacer(Modifier.height(12.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubGoldButton("Save Profile", palette, modifier = Modifier.weight(1f)) {
                        val nm = profName.trim().ifBlank { "profile_${System.currentTimeMillis()}" }
                        onSave(mode, keepProxy, nm, cfg, oUsr, oPwd, pSrv, pUsr, pPwd)
                    }
                    HubSecondaryButton("Save & Test", palette, modifier = Modifier.weight(1f)) {
                        val nm = profName.trim().ifBlank { "profile_${System.currentTimeMillis()}" }
                        onSave(mode, keepProxy, nm, cfg, oUsr, oPwd, pSrv, pUsr, pPwd)
                        onTestVpn()
                    }
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("🌐 Proxy Configuration", badge = "HTTP / SOCKS5", palette = palette)
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.Bottom) {
                    HubInput(quickProxy, { quickProxy = it }, "Quick Paste (host:port:user:pass)", palette, placeholder = "host:port:user:pass", modifier = Modifier.weight(1f))
                    HubGoldButton("Parse", palette) {
                        val raw = quickProxy.trim().removePrefix("http://").removePrefix("https://").removePrefix("socks5://")
                        if ("@" in raw) {
                            val (cred, hp) = raw.split("@", limit = 2)
                            val cp = cred.split(":", limit = 2)
                            pSrv = "http://$hp"
                            pUsr = cp.getOrElse(0) { "" }
                            pPwd = cp.getOrElse(1) { "" }
                        } else {
                            val parts = raw.split(":")
                            if (parts.size >= 4) {
                                pSrv = "http://${parts[0]}:${parts[1]}"
                                pUsr = parts[2]
                                pPwd = parts[3]
                            } else if (parts.size == 2) {
                                pSrv = "http://${parts[0]}:${parts[1]}"
                            }
                        }
                        quickProxy = ""
                    }
                }
                Spacer(Modifier.height(6.dp))
                HubInput(pSrv, { pSrv = it }, "Proxy Server (http://host:port)", palette)
                Spacer(Modifier.height(6.dp))
                HubInput(pUsr, { pUsr = it }, "Username", palette)
                Spacer(Modifier.height(6.dp))
                HubInput(pPwd, { pPwd = it }, "Password", palette, password = true)
                Spacer(Modifier.height(12.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubSecondaryButton("Save Proxy Only", palette, modifier = Modifier.weight(1f)) { onSave(mode, keepProxy, "", cfg, oUsr, oPwd, pSrv, pUsr, pPwd) }
                    HubGoldButton("Save & Use Proxy", palette, modifier = Modifier.weight(1f)) { mode = "proxy"; onSave("proxy", keepProxy, "", cfg, oUsr, oPwd, pSrv, pUsr, pPwd) }
                }
            }
        }
    }
}

@Composable
fun ControlTab(
    palette: HubPalette,
    settings: AppSettings,
    lockedSites: Set<String>,
    formatRules: Map<String, Boolean>,
    sessionStatus: Map<String, String>,
    ghRuns: List<GhRun>,
    savedSecretNames: List<String>,
    rawBackendJson: String = "",
    onSaveSettings: (AppSettings) -> Unit,
    onToggleLock: (String) -> Unit,
    onToggleFormat: (String) -> Unit,
    onTriggerWorkflow: (String, Map<String, String>) -> Unit,
    onCancelRun: (Long) -> Unit,
    onRefreshRuns: () -> Unit,
    onImportSession: (String, String) -> Unit,
    onClearSession: (String) -> Unit,
    onNotify: (String) -> Unit,
    onSecretsChanged: () -> Unit
) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()

    var ghRepo by remember(settings.ghRepo) { mutableStateOf(settings.ghRepo) }
    var ghBranch by remember(settings.ghBranch) { mutableStateOf(settings.ghBranch) }
    var ghToken by remember(settings.ghToken) { mutableStateOf(settings.ghToken) }
    var fbUrl by remember(settings.firebaseUrl) { mutableStateOf(settings.firebaseUrl) }
    var fbSec by remember(settings.firebaseSecret) { mutableStateOf(settings.firebaseSecret) }
    var r2Url by remember(settings.r2WorkerUrl) { mutableStateOf(settings.r2WorkerUrl) }
    var r2Tok by remember(settings.r2AuthToken) { mutableStateOf(settings.r2AuthToken) }
    var gemKey by remember(settings.geminiApiKey) { mutableStateOf(settings.geminiApiKey) }
    var siteFilter by remember { mutableStateOf("all") }
    var maxFiles by remember { mutableStateOf("5") }
    var sessSite by remember { mutableStateOf("shutterstock") }
    var sessJson by remember { mutableStateOf("") }

    val secretValues = remember { mutableStateMapOf<String, String>() }
    var pushingSecrets by remember { mutableStateOf(false) }
    var showAllSecrets by remember { mutableStateOf(false) }
    var showBackendJson by remember { mutableStateOf(false) }
    var sftpAutoSubmit by remember(settings.firebaseUrl) { mutableStateOf(true) }
    var sftpIsAi by remember(settings.firebaseUrl) { mutableStateOf(false) }
    var sftpAdobeUser by remember(settings.firebaseUrl) { mutableStateOf("") }
    var sftpAdobePass by remember(settings.firebaseUrl) { mutableStateOf("") }
    var sftpSsUser by remember(settings.firebaseUrl) { mutableStateOf("") }
    var sftpSsPass by remember(settings.firebaseUrl) { mutableStateOf("") }
    var sftpP5User by remember(settings.firebaseUrl) { mutableStateOf("") }
    var sftpP5Pass by remember(settings.firebaseUrl) { mutableStateOf("") }
    var sftpFpUser by remember(settings.firebaseUrl) { mutableStateOf("") }
    var sftpFpPass by remember(settings.firebaseUrl) { mutableStateOf("") }
    var sftpVzUser by remember(settings.firebaseUrl) { mutableStateOf("") }
    var sftpVzPass by remember(settings.firebaseUrl) { mutableStateOf("") }
    var sftpIsUser by remember(settings.firebaseUrl) { mutableStateOf("") }
    var sftpIsPass by remember(settings.firebaseUrl) { mutableStateOf("") }

    LaunchedEffect(settings.firebaseUrl) {
        runCatching {
            val raw = ApiClient.fbGet(settings, "dashboardSettings")
            if (!raw.isNullOrBlank() && raw != "null") {
                val obj = org.json.JSONObject(raw)
                sftpAutoSubmit = obj.optBoolean("sftpAutoSubmit", true)
                sftpIsAi = obj.optBoolean("sftpIsAI", false)
                val scfg = obj.optJSONObject("sftpConfig")
                if (scfg != null) {
                    scfg.optJSONObject("adobe")?.let {
                        sftpAdobeUser = it.optString("user", "")
                        sftpAdobePass = it.optString("password", "")
                    }
                    scfg.optJSONObject("shutterstock")?.let {
                        sftpSsUser = it.optString("user", "")
                        sftpSsPass = it.optString("password", "")
                    }
                    scfg.optJSONObject("pond5")?.let {
                        sftpP5User = it.optString("user", "")
                        sftpP5Pass = it.optString("password", "")
                    }
                    scfg.optJSONObject("freepik")?.let {
                        sftpFpUser = it.optString("user", "")
                        sftpFpPass = it.optString("password", "")
                    }
                    scfg.optJSONObject("vecteezy")?.let {
                        sftpVzUser = it.optString("user", "")
                        sftpVzPass = it.optString("password", "")
                    }
                    scfg.optJSONObject("istock")?.let {
                        sftpIsUser = it.optString("user", "")
                        sftpIsPass = it.optString("password", "")
                    }
                }
            }
        }
    }

    LazyColumn(
        contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            HubCard(palette = palette) {
                HubSectionHeader("🔒 Platform Account Locks", badge = "Skip Locked", palette = palette)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AppCatalog.platforms.forEach { p ->
                        val locked = p.id in lockedSites
                        HubPill("${p.name} ${if (locked) "🔒" else "🔓"}", !locked, palette, accent = if (locked) palette.red else palette.green, dotColor = p.color) {
                            onToggleLock(p.id)
                        }
                    }
                }
                HorizontalDivider(modifier = Modifier.padding(vertical = 12.dp), color = palette.border)
                HubSectionHeader("🎛️ Marketplace Format Toggles", badge = "Turn ON Anytime", palette = palette)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    val ssVecOn = formatRules["shutterstock_VECTOR"] != false
                    val fpVidOn = formatRules["freepik_VIDEO"] != false
                    HubPill("Shutterstock · Vector ${if (ssVecOn) "✅ ON" else "⏸ OFF"}", ssVecOn, palette, accent = if (ssVecOn) palette.green else palette.gold) {
                        onToggleFormat("shutterstock_VECTOR")
                    }
                    HubPill("Freepik · Video ${if (fpVidOn) "✅ ON" else "⏸ OFF"}", fpVidOn, palette, accent = if (fpVidOn) palette.green else palette.gold) {
                        onToggleFormat("freepik_VIDEO")
                    }
                }
            }
        }

        item {
            HubCard(palette = palette) {
                HubSectionHeader("⚡ One-Click Workflow Controls", badge = if (ghToken.isNotBlank()) "Connected" else "Configure PAT", palette = palette)
                HubInput(ghRepo, { ghRepo = it }, "GitHub Repo (owner/repo)", palette, placeholder = "username/automation-hub")
                Spacer(Modifier.height(6.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubInput(ghBranch, { ghBranch = it }, "Branch", palette, modifier = Modifier.weight(1f))
                    HubInput(maxFiles, { maxFiles = it.filter { c -> c.isDigit() } }, "Max Files", palette, modifier = Modifier.weight(1f))
                }
                Spacer(Modifier.height(6.dp))
                HubInput(ghToken, { ghToken = it }, "GitHub Token (PAT)", palette, placeholder = "ghp_xxxxxxxxxxxx", password = true)
                Spacer(Modifier.height(10.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubGoldButton("Save GitHub Config", palette, modifier = Modifier.weight(1f)) {
                        onSaveSettings(settings.copy(ghRepo = ghRepo, ghBranch = ghBranch, ghToken = ghToken))
                    }
                    HubSecondaryButton("Refresh", palette, onClick = onRefreshRuns)
                }
                Spacer(Modifier.height(10.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("all", "adobe", "shutterstock", "pond5", "freepik", "vecteezy", "istock").forEach { sf ->
                        HubPill(sf.uppercase(), siteFilter == sf, palette) { siteFilter = sf }
                    }
                }
                Spacer(Modifier.height(10.dp))
                HubGoldButton("🚀 Run Upload Automation Now", palette, modifier = Modifier.fillMaxWidth()) {
                    onTriggerWorkflow("stock-automation.yml", mapOf("max_files" to maxFiles.ifBlank { "5" }, "force_run" to "true", "site_filter" to siteFilter))
                }
            }
        }

        item {
            HubCard(palette = palette) {
                HubSectionHeader("🔐 Import Own Session Cookies", badge = "Encrypted Session", palette = palette)
                Text("Chrome -> Cookie-Editor -> Export JSON -> Paste below.", color = palette.muted, fontSize = 11.sp)
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AppCatalog.platforms.forEach { pl ->
                        val st = sessionStatus[pl.id] ?: "No session"
                        HubPill("${pl.shortCode}: $st", sessSite == pl.id, palette, dotColor = pl.color) { sessSite = pl.id }
                    }
                }
                Spacer(Modifier.height(8.dp))
                HubInput(sessJson, { sessJson = it }, "Cookie-Editor JSON (${sessSite.uppercase()})", palette, minLines = 3, maxLines = 6)
                Spacer(Modifier.height(8.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubGoldButton("💾 Save & Import Session", palette, modifier = Modifier.weight(1f)) {
                        if (sessJson.isNotBlank()) { onImportSession(sessSite, sessJson); sessJson = "" }
                    }
                    if ((sessionStatus[sessSite] ?: "No session") != "No session") {
                        HubSecondaryButton("Clear", palette, danger = true) { onClearSession(sessSite) }
                    }
                }
            }
        }

        item {
            HubCard(palette = palette) {
                HubSectionHeader("🔐 Push Repository Secrets", badge = "SealedBox", palette = palette)
                Text("Fill any secrets below and push all filled secrets at once to GitHub Actions.", color = palette.muted, fontSize = 11.sp)
                Spacer(Modifier.height(8.dp))
                val visibleKeys = if (showAllSecrets) AppCatalog.secretKeys else AppCatalog.secretKeys.take(8)
                visibleKeys.forEach { sk ->
                    val isPass = sk.contains("PASS") || sk.contains("TOKEN") || sk.contains("SECRET") || sk.contains("KEY")
                    HubInput(
                        value = secretValues[sk] ?: "",
                        onValueChange = { secretValues[sk] = it },
                        label = sk,
                        palette = palette,
                        password = isPass
                    )
                    Spacer(Modifier.height(6.dp))
                }
                HubSecondaryButton(if (showAllSecrets) "Show Fewer Secrets" else "Show All ${AppCatalog.secretKeys.size} Secret Fields", palette, modifier = Modifier.fillMaxWidth()) {
                    showAllSecrets = !showAllSecrets
                }
                Spacer(Modifier.height(8.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubGoldButton(if (pushingSecrets) "Pushing..." else "🔐 Encrypt & Push Filled", palette, enabled = !pushingSecrets, modifier = Modifier.weight(1f)) {
                        scope.launch {
                            pushingSecrets = true
                            runCatching {
                                val toPush = secretValues.filterValues { it.isNotBlank() }
                                val cnt = ApiClient.pushGhSecrets(settings, toPush)
                                secretValues.clear()
                                onNotify("🔐 Pushed $cnt secret(s) to GitHub")
                                onSecretsChanged()
                            }.onFailure { onNotify("Secret push error: ${it.message}") }
                            pushingSecrets = false
                        }
                    }
                    HubSecondaryButton("Load Saved", palette, onClick = onSecretsChanged)
                }
                if (savedSecretNames.isNotEmpty()) {
                    Spacer(Modifier.height(8.dp))
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        savedSecretNames.forEach { nm ->
                            HubPill("$nm ×", false, palette, accent = palette.red) {
                                scope.launch {
                                    if (ApiClient.deleteGhSecret(settings, nm)) {
                                        onNotify("🗑️ Deleted secret $nm")
                                        onSecretsChanged()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        if (ghRuns.isNotEmpty()) {
            item {
                HubCard(palette = palette) {
                    HubSectionHeader("📋 Recent GitHub Runs", badge = "${ghRuns.size} runs", palette = palette)
                    ghRuns.take(6).forEach { r ->
                        Row(modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                            Column(modifier = Modifier.weight(1f).clickable {
                                if (r.htmlUrl.isNotBlank()) ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(r.htmlUrl)))
                            }) {
                                Text(r.name, color = palette.text, fontWeight = FontWeight.Bold, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text("${r.status} ${r.conclusion}".trim(), color = palette.muted, fontSize = 11.sp)
                            }
                            if (r.status == "in_progress" || r.status == "queued") {
                                HubSecondaryButton("Cancel", palette, danger = true) { onCancelRun(r.id) }
                            }
                        }
                    }
                }
            }
        }

        item {
            HubCard(palette = palette) {
                HubSectionHeader("📡 SFTP Direct & Auto-Submit", badge = if (sftpAutoSubmit) "ON" else "OFF", palette = palette)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubPill(
                        "SFTP Auto-Submit ${if (sftpAutoSubmit) "✅ ON" else "⏸ OFF"}",
                        sftpAutoSubmit,
                        palette,
                        accent = if (sftpAutoSubmit) palette.green else palette.gold
                    ) {
                        val next = !sftpAutoSubmit
                        sftpAutoSubmit = next
                        scope.launch {
                            ApiClient.fbPatch(settings, "dashboardSettings", """{"sftpAutoSubmit":$next}""")
                            onNotify("SFTP Auto-Submit: ${if (next) "ON" else "OFF"}")
                        }
                    }
                    HubPill(
                        "Generative AI (isAI) ${if (sftpIsAi) "✅ ON" else "⏸ OFF"}",
                        sftpIsAi,
                        palette,
                        accent = if (sftpIsAi) palette.gold else palette.muted
                    ) {
                        val next = !sftpIsAi
                        sftpIsAi = next
                        scope.launch {
                            ApiClient.fbPatch(settings, "dashboardSettings", """{"sftpIsAI":$next}""")
                            onNotify("SFTP Generative AI: ${if (next) "ON" else "OFF"}")
                        }
                    }
                }
                Spacer(Modifier.height(8.dp))
                var showSftpPasswords by remember { mutableStateOf(false) }
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubPill(
                        if (showSftpPasswords) "🙈 Hide SFTP Passwords" else "👁️ Show SFTP Passwords",
                        showSftpPasswords,
                        palette
                    ) { showSftpPasswords = !showSftpPasswords }
                }
                Spacer(Modifier.height(8.dp))
                HubInput(sftpAdobeUser, { sftpAdobeUser = it }, "Adobe Stock SFTP User / ID", palette)
                Spacer(Modifier.height(6.dp))
                HubInput(sftpAdobePass, { sftpAdobePass = it }, "Adobe Stock SFTP Password", palette, password = !showSftpPasswords)
                    Spacer(Modifier.height(8.dp))
                    HubInput(sftpSsUser, { sftpSsUser = it }, "Shutterstock FTPS Email / User", palette)
                    Spacer(Modifier.height(6.dp))
                    HubInput(sftpSsPass, { sftpSsPass = it }, "Shutterstock FTPS Password", palette, password = !showSftpPasswords)
                    Spacer(Modifier.height(8.dp))
                    HubInput(sftpP5User, { sftpP5User = it }, "Pond5 FTP Username", palette)
                    Spacer(Modifier.height(6.dp))
                    HubInput(sftpP5Pass, { sftpP5Pass = it }, "Pond5 FTP Password", palette, password = !showSftpPasswords)
                    Spacer(Modifier.height(8.dp))
                    HubInput(sftpFpUser, { sftpFpUser = it }, "Freepik FTP Username", palette)
                    Spacer(Modifier.height(6.dp))
                    HubInput(sftpFpPass, { sftpFpPass = it }, "Freepik FTP Password", palette, password = !showSftpPasswords)
                    Spacer(Modifier.height(8.dp))
                    HubInput(sftpVzUser, { sftpVzUser = it }, "Vecteezy FTP Username", palette)
                    Spacer(Modifier.height(6.dp))
                    HubInput(sftpVzPass, { sftpVzPass = it }, "Vecteezy FTP Password", palette, password = !showSftpPasswords)
                    Spacer(Modifier.height(8.dp))
                    HubInput(sftpIsUser, { sftpIsUser = it }, "iStock / Getty ESP SFTP User", palette)
                    Spacer(Modifier.height(6.dp))
                    HubInput(sftpIsPass, { sftpIsPass = it }, "iStock / Getty ESP SFTP Password", palette, password = !showSftpPasswords)
                Spacer(Modifier.height(10.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubGoldButton("Save SFTP", palette, modifier = Modifier.weight(1f)) {
                        scope.launch {
                            val root = org.json.JSONObject()
                            root.put("sftpAutoSubmit", sftpAutoSubmit)
                            root.put("sftpIsAI", sftpIsAi)
                            val cfg = org.json.JSONObject()
                            cfg.put("adobe", org.json.JSONObject().apply {
                                put("host", "sftp.contributor.adobestock.com"); put("port", 22); put("protocol", "sftp")
                                put("user", sftpAdobeUser.trim()); put("password", sftpAdobePass.trim())
                            })
                            cfg.put("shutterstock", org.json.JSONObject().apply {
                                put("host", "ftps.shutterstock.com"); put("port", 21); put("protocol", "ftps")
                                put("user", sftpSsUser.trim()); put("password", sftpSsPass.trim())
                            })
                            cfg.put("pond5", org.json.JSONObject().apply {
                                put("host", "ftp.pond5.com"); put("port", 21); put("protocol", "ftp")
                                put("user", sftpP5User.trim()); put("password", sftpP5Pass.trim())
                            })
                            cfg.put("freepik", org.json.JSONObject().apply {
                                put("host", "ftp.freepik.com"); put("port", 21); put("protocol", "ftp")
                                put("user", sftpFpUser.trim()); put("password", sftpFpPass.trim())
                            })
                            cfg.put("vecteezy", org.json.JSONObject().apply {
                                put("host", "ftp.vecteezy.com"); put("port", 21); put("protocol", "ftp")
                                put("user", sftpVzUser.trim()); put("password", sftpVzPass.trim())
                            })
                            cfg.put("istock", org.json.JSONObject().apply {
                                put("host", "upload.esp.gettyimages.com"); put("port", 22); put("protocol", "sftp")
                                put("user", sftpIsUser.trim()); put("password", sftpIsPass.trim())
                            })
                            root.put("sftpConfig", cfg)
                            if (ApiClient.fbPatch(settings, "dashboardSettings", root.toString())) {
                                onNotify("✅ SFTP settings saved to Firebase!")
                            } else {
                                onNotify("❌ Failed to save SFTP settings")
                            }
                        }
                    }
                    HubSecondaryButton("⚡ Submit SFTP", palette) {
                        val wf = "main.yml"
                        onTriggerWorkflow(wf, mapOf("run_mode" to "sftp_auto_submit", "max_files" to maxFiles.ifBlank { "5" }))
                    }
                }
            }
        }

        item {
            HubCard(palette = palette) {
                HubSectionHeader("⚙️ Firebase, R2 & Gemini API", badge = "Saved Locally", palette = palette)
                HubInput(fbUrl, { fbUrl = it }, "Firebase RTDB URL", palette)
                Spacer(Modifier.height(6.dp))
                HubInput(fbSec, { fbSec = it }, "Firebase Secret (optional)", palette, password = true)
                Spacer(Modifier.height(6.dp))
                HubInput(r2Url, { r2Url = it }, "Cloudflare R2 Worker URL", palette)
                Spacer(Modifier.height(6.dp))
                HubInput(r2Tok, { r2Tok = it }, "R2 Auth Token", palette, password = true)
                Spacer(Modifier.height(6.dp))
                HubInput(gemKey, { gemKey = it }, "Gemini API Key (AI Metadata)", palette, password = true)
                Spacer(Modifier.height(10.dp))
                HubGoldButton("Save API Configuration", palette, modifier = Modifier.fillMaxWidth()) {
                    onSaveSettings(settings.copy(firebaseUrl = fbUrl, firebaseSecret = fbSec, r2WorkerUrl = r2Url, r2AuthToken = r2Tok, geminiApiKey = gemKey))
                }
            }
        }

        item {
            HubCard(palette = palette) {
                HubSectionHeader("🔍 Live Backend API Data", badge = if (rawBackendJson.isNotBlank()) "Synced" else "Empty", palette = palette)
                HubSecondaryButton(if (showBackendJson) "Hide Raw API JSON" else "Show Raw Backend API JSON", palette, modifier = Modifier.fillMaxWidth()) {
                    showBackendJson = !showBackendJson
                }
                if (showBackendJson) {
                    Spacer(Modifier.height(8.dp))
                    val pretty = remember(rawBackendJson) {
                        runCatching { org.json.JSONObject(rawBackendJson).toString(2) }.getOrDefault(rawBackendJson.ifBlank { "{}" })
                    }
                    Text(
                        text = pretty.take(6000),
                        color = palette.muted,
                        fontSize = 10.sp,
                        fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace
                    )
                }
            }
        }
    }
}
