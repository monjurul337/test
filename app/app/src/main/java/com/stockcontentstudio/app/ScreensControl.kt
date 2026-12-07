package com.stockcontentstudio.app

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.util.*

private fun fmtBdtTime12(hhmm: String): String {
    val parts = hhmm.split(":")
    val h = parts.getOrNull(0)?.toIntOrNull() ?: 10
    val m = parts.getOrNull(1)?.toIntOrNull() ?: 0
    val ap = if (h >= 12) "PM" else "AM"
    val h12 = (h % 12).let { if (it == 0) 12 else it }
    return "$h12:${m.toString().padStart(2, '0')} $ap"
}

private fun fmtCountdown(targetMs: Long, nowMs: Long): String {
    val diff = targetMs - nowMs
    if (diff <= 0) return "Run window reached"
    val sec = diff / 1000L
    val d = sec / 86400L
    val h = (sec % 86400L) / 3600L
    val m = (sec % 3600L) / 60L
    val s = sec % 60L
    return "Starts in " + (if (d > 0) "${d}d " else "") +
        "${h.toString().padStart(2, '0')}h ${m.toString().padStart(2, '0')}m ${s.toString().padStart(2, '0')}s"
}

/**
 * Day-column schedule — port of web renderScheduleCalendar + buildScheduleMap.
 * Settings card, seasonal radar, view controls (3/6/9/14 days, Prev/Today/Next,
 * jump-to-date), then one column per day with Slot #1..dailyLimit rows.
 * Tap a filled slot to move it to another date or unpin it.
 */
@Composable
fun ScheduleTab(
    palette: HubPalette,
    scheduleEnabled: Boolean,
    scheduleTime: String,
    dailyLimit: Int,
    pendingCount: Int,
    queueItems: List<QueueItem> = emptyList(),
    onSave: (Boolean, String, Int) -> Unit,
    onReschedule: (QueueItem, String) -> Unit = { _, _ -> },
    onUnpin: (QueueItem) -> Unit = {},
    onNotify: (String) -> Unit = {}
) {
    var enabled by remember(scheduleEnabled) { mutableStateOf(scheduleEnabled) }
    var timeTxt by remember(scheduleTime) { mutableStateOf(scheduleTime) }
    var limitTxt by remember(dailyLimit) { mutableStateOf(dailyLimit.toString()) }

    val dhakaZone = remember { ZoneId.of("Asia/Dhaka") }
    val today = remember { LocalDate.now(dhakaZone) }
    var viewStart by remember { mutableStateOf(today) }
    var daysCount by remember { mutableStateOf(6) }
    var jumpTxt by remember { mutableStateOf("") }
    var dialogItem by remember { mutableStateOf<QueueItem?>(null) }
    var nowMs by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) {
        while (true) {
            nowMs = System.currentTimeMillis()
            delay(1000L)
        }
    }

    val limit = dailyLimit.coerceIn(1, 30)
    val scheduleMap = remember(queueItems, limit, today) { buildScheduleMap(queueItems, limit, today.toString()) }
    val upcoming = remember(today) { nextSeasons(today) }
    val dayList = remember(viewStart, daysCount) { (0 until daysCount).map { viewStart.plusDays(it.toLong()) } }
    val rangeFmt = remember { DateTimeFormatter.ofPattern("MMM d", Locale.US) }
    val rangeLabel = remember(viewStart, daysCount) {
        val start = viewStart
        val end = viewStart.plusDays((daysCount - 1).toLong())
        val base = "${start.format(rangeFmt)} – ${end.format(rangeFmt)}, ${end.year}"
        if (enabled) "$base · Daily ${fmtBdtTime12(scheduleTime)} BDT ($limit slots/day)"
        else "$base · ⏸ Auto-Schedule OFF (Manual runs only)"
    }

    dialogItem?.let { item ->
        var moveDate by remember(item.id) { mutableStateOf(item.scheduledDate.take(10).ifBlank { today.toString() }) }
        AlertDialog(
            onDismissRequest = { dialogItem = null },
            containerColor = palette.card,
            titleContentColor = palette.text,
            textContentColor = palette.text,
            title = { Text(item.title.ifBlank { item.fileName }, fontSize = 15.sp, fontWeight = FontWeight.ExtraBold, maxLines = 1, overflow = TextOverflow.Ellipsis) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("${item.contentType} · ${item.targets.joinToString(", ")}", color = palette.muted, fontSize = 12.sp)
                    Text("Current date: ${item.scheduledDate.take(10).ifBlank { "auto (not pinned)" }}", color = palette.muted, fontSize = 12.sp)
                    HubInput(moveDate, { moveDate = it }, "Move to date (YYYY-MM-DD)", palette, placeholder = "2026-12-20")
                }
            },
            confirmButton = {
                HubGoldButton("Save", palette) {
                    if (moveDate.matches(Regex("""\d{4}-\d{2}-\d{2}"""))) {
                        onReschedule(item, moveDate)
                        dialogItem = null
                    } else {
                        onNotify("Use YYYY-MM-DD format")
                    }
                }
            },
            dismissButton = {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (item.pinned || item.scheduledDate.isNotBlank()) {
                        HubSecondaryButton("Unpin", palette, danger = true) {
                            onUnpin(item)
                            dialogItem = null
                        }
                    }
                    HubSecondaryButton("Cancel", palette, onClick = { dialogItem = null })
                }
            }
        )
    }

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            HubCard(palette = palette) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Column {
                        Text("⏰ Cloudflare Cron Auto-Schedule", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                        Text("Asia/Dhaka (GMT+6) · $pendingCount files pending", color = palette.muted, fontSize = 12.sp)
                    }
                    Switch(checked = enabled, onCheckedChange = { enabled = it })
                }
                Spacer(Modifier.height(12.dp))
                HubInput(timeTxt, { timeTxt = it }, "Daily Run Time (24h HH:MM)", palette, placeholder = "10:00")
                Spacer(Modifier.height(8.dp))
                HubInput(limitTxt, { limitTxt = it.filter { ch -> ch.isDigit() } }, "Daily Batch Limit (1 - 30)", palette, placeholder = "5")
                Spacer(Modifier.height(12.dp))
                HubGoldButton("Save Schedule Settings", palette, modifier = Modifier.fillMaxWidth()) {
                    onSave(enabled, timeTxt.trim().ifBlank { "10:00" }, (limitTxt.toIntOrNull() ?: 5).coerceIn(1, 30))
                }
            }
        }

        item {
            HubCard(palette = palette) {
                HubSectionHeader("📅 Schedule Calendar", badge = "Dhaka GMT+6", palette = palette)
                Text(rangeLabel, color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(10.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubSecondaryButton("‹ Prev", palette, modifier = Modifier.weight(1f)) { viewStart = viewStart.minusDays(daysCount.toLong()) }
                    HubSecondaryButton("Today", palette, modifier = Modifier.weight(1f)) { viewStart = today }
                    HubSecondaryButton("Next ›", palette, modifier = Modifier.weight(1f)) { viewStart = viewStart.plusDays(daysCount.toLong()) }
                }
                Spacer(Modifier.height(10.dp))
                Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubInput(jumpTxt, { jumpTxt = it }, "Jump to date (YYYY-MM-DD)", palette, placeholder = today.toString(), modifier = Modifier.weight(1f))
                    HubGoldButton("Go", palette) {
                        runCatching { LocalDate.parse(jumpTxt.trim()) }.onSuccess { viewStart = it }
                            .onFailure { onNotify("Use YYYY-MM-DD format") }
                    }
                }
                Spacer(Modifier.height(10.dp))
                Text("View", color = palette.muted, fontSize = 10.sp, fontWeight = FontWeight.ExtraBold)
                Spacer(Modifier.height(4.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf(3, 6, 9, 14).forEach { n ->
                        HubPill("${n}D", daysCount == n, palette, onClick = { daysCount = n })
                    }
                }
            }
        }

        item {
            HubCard(palette = palette) {
                Text("🎯 Upload Early (45–60d Lead):", color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.ExtraBold)
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    upcoming.forEach { u ->
                        val badge = if (u.daysLeft <= 60) "Upload Now (${u.daysLeft}d left)" else "in ${u.daysLeft}d"
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(if (u.daysLeft <= 60) palette.goldSoft else palette.cardAlt)
                                .border(1.dp, if (u.daysLeft <= 60) palette.gold.copy(alpha = 0.5f) else palette.border, RoundedCornerShape(999.dp))
                                .padding(horizontal = 10.dp, vertical = 6.dp)
                        ) {
                            Text("${u.event.icon} ${u.event.name} · $badge", color = palette.text, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }
        }

        items(dayList) { day ->
            val iso = day.toString()
            val isToday = iso == today.toString()
            val slots = scheduleMap[iso].orEmpty()
            val note = remember(day) { seasonalNoteForDate(day.dayOfMonth, day.monthValue) }
            val runTargetMs = remember(day, scheduleTime) {
                val t = runCatching { LocalTime.parse(scheduleTime.trim()) }.getOrDefault(LocalTime.of(10, 0))
                ZonedDateTime.of(LocalDateTime.of(day, t), dhakaZone).toInstant().toEpochMilli()
            }
            HubCard(palette = palette) {
                Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text("${day.dayOfMonth}", color = palette.gold, fontSize = 22.sp, fontWeight = FontWeight.Black)
                    Spacer(Modifier.width(10.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        val weekday = day.format(DateTimeFormatter.ofPattern("EEE", Locale.US))
                        val monthYear = day.format(DateTimeFormatter.ofPattern("MMM yyyy", Locale.US))
                        Text("$weekday${if (isToday) " · TODAY" else ""}", color = palette.text, fontSize = 13.sp, fontWeight = FontWeight.ExtraBold)
                        Text(monthYear, color = palette.muted, fontSize = 11.sp)
                    }
                    Text("${slots.size} / $limit slots filled", color = palette.muted, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                }
                Spacer(Modifier.height(6.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text(if (isToday) "Today's Auto-Upload Batch" else "Daily Auto-Upload Batch", color = palette.muted, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                    Text("${fmtBdtTime12(scheduleTime)} BDT", color = palette.muted, fontSize = 11.sp)
                }
                Spacer(Modifier.height(4.dp))
                Text(fmtCountdown(runTargetMs, nowMs), color = if (runTargetMs <= nowMs) palette.green else palette.gold, fontSize = 11.5.sp, fontWeight = FontWeight.Bold)
                if (note != null) {
                    Spacer(Modifier.height(8.dp))
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .background(palette.goldSoft)
                            .border(1.dp, palette.gold.copy(alpha = 0.35f), RoundedCornerShape(10.dp))
                            .padding(horizontal = 10.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(note.icon, fontSize = 16.sp)
                        Column {
                            Text(note.name, color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.ExtraBold)
                            Text(note.meta, color = palette.muted, fontSize = 11.sp)
                        }
                    }
                }
                Spacer(Modifier.height(8.dp))
                for (slotIdx in 0 until limit) {
                    val entry = slots.getOrNull(slotIdx)
                    if (entry == null) {
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 3.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(palette.cardAlt)
                                .border(1.dp, palette.border, RoundedCornerShape(10.dp))
                                .clickable { onNotify("Add file for $iso — open Queue to upload") }
                                .padding(horizontal = 10.dp, vertical = 9.dp)
                        ) {
                            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                                Text("Slot #${slotIdx + 1} · Open", color = palette.muted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                                Text("+ Add file for ${day.format(rangeFmt)}", color = palette.gold, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                    } else {
                        val isPinned = entry.pinned || entry.scheduledDate.isNotBlank()
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 3.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(palette.goldSoft)
                                .border(1.dp, palette.gold.copy(alpha = 0.4f), RoundedCornerShape(10.dp))
                                .clickable { dialogItem = entry }
                                .padding(horizontal = 10.dp, vertical = 9.dp)
                        ) {
                            Column {
                                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                                    Text("Slot #${slotIdx + 1}", color = palette.text, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold)
                                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                                        if (entry.pinned) {
                                            Text("📌 Pinned", color = palette.gold, fontSize = 10.sp, fontWeight = FontWeight.ExtraBold)
                                        }
                                        Text(if (isPinned) "Pinned" else "Scheduled", color = palette.muted, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                                    }
                                }
                                Spacer(Modifier.height(3.dp))
                                Text(entry.title.ifBlank { entry.fileName }, color = palette.text, fontSize = 12.5.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text("${entry.contentType} · ${fmtBdtTime12(scheduleTime)} BDT · tap to move / unpin", color = palette.muted, fontSize = 10.5.sp)
                            }
                        }
                    }
                }
            }
        }
    }
}

/**
 * VPN profiles + live test — port of web VPN control (dashboardSettings/vpn).
 * Profiles list (Use/Test/Edit/Delete), config editor with live detector chips,
 * 4-step live-test stepper (Dispatch → Connect → Verify IP → Ready) and
 * result box, plus the proxy card with Quick Paste parsing.
 */
@Composable
fun VpnTab(
    palette: HubPalette,
    vpnState: VpnState,
    onSaveProfile: (VpnProfile, Boolean) -> Unit,
    onDeleteProfile: (String) -> Unit,
    onActivateProfile: (String) -> Unit,
    onTestProfile: (String) -> Unit,
    onSaveProxy: (ParsedProxy, Boolean) -> Unit,
    onSaveMode: (String, Boolean) -> Unit,
    onRefreshVpn: () -> Unit = {},
    onNotify: (String) -> Unit = {}
) {
    val ctx = LocalContext.current
    val modeOff = vpnState.mode == "none" || vpnState.mode == "direct"
    var mode by remember(vpnState.mode) { mutableStateOf(if (modeOff) "none" else vpnState.mode) }
    var keepProxy by remember(vpnState.keepProxy) { mutableStateOf(vpnState.keepProxy) }

    // Editor state
    var editId by remember { mutableStateOf("") }
    var profName by remember { mutableStateOf("") }
    var profType by remember { mutableStateOf("openvpn") }
    var profConfig by remember { mutableStateOf("") }
    var profUser by remember { mutableStateOf("") }
    var profPass by remember { mutableStateOf("") }
    var profExtra by remember { mutableStateOf("") }
    var setActive by remember { mutableStateOf(true) }
    var editorTitle by remember { mutableStateOf("📥 New profile") }

    // Proxy state
    var pxProto by remember(vpnState.proxyProtocol) { mutableStateOf(vpnState.proxyProtocol.ifBlank { "http" }) }
    var pxHost by remember(vpnState.proxyHost) { mutableStateOf(vpnState.proxyHost) }
    var pxPort by remember(vpnState.proxyPort) { mutableStateOf(vpnState.proxyPort) }
    var pxUser by remember(vpnState.proxyUser) { mutableStateOf(vpnState.proxyUser) }
    var pxPass by remember(vpnState.proxyPass) { mutableStateOf(vpnState.proxyPass) }
    var quickTxt by remember { mutableStateOf("") }

    var showLog by remember { mutableStateOf(false) }

    val detectInfo = remember(profConfig) { inspectVpnConfig(profConfig) }
    LaunchedEffect(detectInfo.type) {
        if (detectInfo.type == "wireguard" || detectInfo.type == "openvpn") profType = detectInfo.type
    }

    fun resetEditor(focusName: Boolean = false) {
        editId = ""
        editorTitle = "📥 New profile"
        profName = ""
        profType = "openvpn"
        profConfig = ""
        profUser = ""
        profPass = ""
        profExtra = ""
        setActive = true
    }

    fun editProfile(p: VpnProfile) {
        editId = p.id
        editorTitle = "✏️ Edit profile · ${p.name}"
        profName = p.name
        profType = if (p.type == "wireguard") "wireguard" else "openvpn"
        profConfig = p.config
        profUser = p.username
        profPass = p.password
        profExtra = p.extra
    }

    fun saveProfile(runTestAfter: Boolean) {
        val config = profConfig.trim()
        if (config.isEmpty()) {
            onNotify("Paste or drop a .conf / .ovpn config first!")
            return
        }
        val badKey = detectInfo.notes.firstOrNull { it.kind == "err" }
        if (badKey != null) {
            onNotify("Fix config error: ${badKey.text}")
            return
        }
        val pid = editId.ifBlank { "prof_${System.currentTimeMillis()}" }
        val profile = VpnProfile(
            id = pid,
            name = profName.trim().ifBlank { pid },
            type = profType,
            config = config,
            username = profUser.trim(),
            password = profPass.trim(),
            extra = profExtra.trim()
        )
        onSaveProfile(profile, setActive)
        resetEditor()
        if (runTestAfter) onTestProfile(pid)
    }

    // Live test stepper — same logic as web vpnRenderLiveResult.
    val rec = vpnState.lastTest
    var activeStep = -1
    var failedStep = -1
    if (rec != null) {
        val st = rec.status.lowercase()
        val stage = rec.stage.lowercase()
        if (st == "ok" || st == "connected") activeStep = 4
        else if (st == "running") activeStep = if (stage == "connecting") 1 else 0
        else if (st == "fail" || st == "failed" || st == "blocked_no_vpn") {
            failedStep = when (stage) {
                "load" -> 0
                "connect" -> 1
                else -> 2
            }
        }
    }
    val isOk = rec != null && (rec.status.lowercase() == "ok" || rec.status.lowercase() == "connected")
    val isBusy = rec?.status?.lowercase() == "running"
    val whenFmt = remember { SimpleDateFormat("MMM d, yyyy h:mm a", Locale.US).apply { timeZone = TimeZone.getTimeZone("Asia/Dhaka") } }

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            HubCard(palette = palette) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text("🛡️ VPN Profiles", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        HubSecondaryButton("Refresh", palette, onClick = onRefreshVpn)
                        HubGoldButton("+ New profile", palette) { resetEditor(true) }
                    }
                }
                Spacer(Modifier.height(10.dp))
                Text("TUNNEL MODE", color = palette.muted, fontSize = 10.sp, fontWeight = FontWeight.ExtraBold)
                Spacer(Modifier.height(4.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("none" to "Off (Direct)", "wireguard" to "WireGuard (.conf)", "openvpn" to "OpenVPN (.ovpn)", "proxy" to "Proxy Only").forEach { (id, lbl) ->
                        HubPill(lbl, mode == id, palette, onClick = { mode = id })
                    }
                }
                Spacer(Modifier.height(8.dp))
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Checkbox(checked = keepProxy, onCheckedChange = { keepProxy = it }, colors = CheckboxDefaults.colors(checkedColor = palette.gold, uncheckedColor = palette.muted))
                    Text("Keep proxy inside VPN", color = palette.text, fontSize = 12.sp)
                }
                Spacer(Modifier.height(10.dp))
                HubGoldButton("Save mode", palette, modifier = Modifier.fillMaxWidth()) { onSaveMode(mode, keepProxy) }
                Spacer(Modifier.height(12.dp))
                if (vpnState.profiles.isEmpty()) {
                    Text("No VPN profiles saved yet. Paste a .conf or .ovpn below to add one.", color = palette.muted, fontSize = 12.sp)
                } else {
                    vpnState.profiles.forEach { p ->
                        val active = vpnState.activeProfileId == p.id && !modeOff
                        val chips = inspectVpnConfig(p.config).chips.take(4)
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 4.dp)
                                .clip(RoundedCornerShape(12.dp))
                                .background(if (active) palette.goldSoft else palette.cardAlt)
                                .border(1.dp, if (active) palette.gold else palette.border, RoundedCornerShape(12.dp))
                                .padding(10.dp)
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                if (active) Text("●", color = palette.green, fontSize = 12.sp)
                                Text(p.name, color = palette.text, fontSize = 13.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                                if (active) {
                                    Box(Modifier.clip(RoundedCornerShape(999.dp)).background(palette.green.copy(alpha = 0.18f)).padding(horizontal = 8.dp, vertical = 2.dp)) {
                                        Text("Active", color = palette.green, fontSize = 10.sp, fontWeight = FontWeight.ExtraBold)
                                    }
                                } else if (vpnState.activeProfileId == p.id) {
                                    Box(Modifier.clip(RoundedCornerShape(999.dp)).background(palette.cardAlt).border(1.dp, palette.border, RoundedCornerShape(999.dp)).padding(horizontal = 8.dp, vertical = 2.dp)) {
                                        Text("Selected (Mode Off)", color = palette.muted, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                                    }
                                }
                            }
                            Spacer(Modifier.height(6.dp))
                            FlowRow(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                                if (chips.isEmpty()) {
                                    HubPill(p.type.uppercase(), false, palette, enabled = false, onClick = {})
                                } else {
                                    chips.forEach { c ->
                                        val col = when (c.kind) {
                                            "ok" -> palette.green
                                            "err" -> palette.red
                                            "warn" -> palette.gold
                                            else -> palette.text
                                        }
                                        Box(
                                            Modifier.clip(RoundedCornerShape(999.dp)).background(col.copy(alpha = 0.14f))
                                                .border(1.dp, col.copy(alpha = 0.4f), RoundedCornerShape(999.dp)).padding(horizontal = 8.dp, vertical = 3.dp)
                                        ) {
                                            Text(c.text, color = col, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                                        }
                                    }
                                }
                            }
                            Spacer(Modifier.height(8.dp))
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                if (!active) HubSecondaryButton("Use", palette) { onActivateProfile(p.id) }
                                HubSecondaryButton("Test", palette, onClick = { onTestProfile(p.id) })
                                HubSecondaryButton("Edit", palette, onClick = { editProfile(p) })
                                HubSecondaryButton("Delete", palette, danger = true, onClick = { onDeleteProfile(p.id) })
                            }
                        }
                    }
                }
            }
        }

        item {
            HubCard(palette = palette) {
                HubSectionHeader(editorTitle, badge = profType.uppercase(), palette = palette)
                HubInput(profName, { profName = it }, "Profile name", palette, placeholder = "e.g. Main WireGuard")
                Spacer(Modifier.height(8.dp))
                Text("PROTOCOL", color = palette.muted, fontSize = 10.sp, fontWeight = FontWeight.ExtraBold)
                Spacer(Modifier.height(4.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubPill("WireGuard", profType == "wireguard", palette) { profType = "wireguard" }
                    HubPill("OpenVPN", profType == "openvpn", palette) { profType = "openvpn" }
                }
                Spacer(Modifier.height(8.dp))
                HubInput(profConfig, { profConfig = it }, "Paste .ovpn / WireGuard .conf", palette, minLines = 5, maxLines = 10)
                Spacer(Modifier.height(8.dp))
                if (!detectInfo.empty) {
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                        detectInfo.chips.forEach { c ->
                            val col = when (c.kind) {
                                "ok" -> palette.green
                                "err" -> palette.red
                                "warn" -> palette.gold
                                else -> palette.text
                            }
                            Box(
                                Modifier.clip(RoundedCornerShape(999.dp)).background(col.copy(alpha = 0.14f))
                                    .border(1.dp, col.copy(alpha = 0.4f), RoundedCornerShape(999.dp)).padding(horizontal = 8.dp, vertical = 3.dp)
                            ) {
                                Text(c.text, color = col, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                    }
                    detectInfo.notes.forEach { n ->
                        Text(
                            (if (n.kind == "err") "❌ " else "⚠️ ") + n.text,
                            color = if (n.kind == "err") palette.red else palette.gold,
                            fontSize = 11.5.sp,
                            modifier = Modifier.padding(top = 4.dp)
                        )
                    }
                    Spacer(Modifier.height(4.dp))
                }
                if (detectInfo.needsAuth || profUser.isNotBlank() || profPass.isNotBlank()) {
                    HubInput(profUser, { profUser = it }, "Username (auth-user-pass)", palette)
                    Spacer(Modifier.height(6.dp))
                    HubInput(profPass, { profPass = it }, "Password", palette, password = true)
                    Spacer(Modifier.height(6.dp))
                }
                HubInput(profExtra, { profExtra = it }, "Extra notes (optional)", palette)
                Spacer(Modifier.height(8.dp))
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Checkbox(checked = setActive, onCheckedChange = { setActive = it }, colors = CheckboxDefaults.colors(checkedColor = palette.gold, uncheckedColor = palette.muted))
                    Text("Set as active profile on save", color = palette.text, fontSize = 12.sp)
                }
                Spacer(Modifier.height(10.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubGoldButton("Save profile", palette, modifier = Modifier.weight(1f)) { saveProfile(false) }
                    HubSecondaryButton("Save & Test", palette, modifier = Modifier.weight(1f), onClick = { saveProfile(true) })
                }
            }
        }

        item {
            HubCard(palette = palette) {
                HubSectionHeader("📡 Live Test & Tunnel Status", badge = rec?.ipAfter?.ip?.ifBlank { "--" } ?: "--", palette = palette)
                // 4-step stepper: Dispatch → Connect → Verify IP → Ready
                val steps = listOf("Dispatch", "Connect", "Verify IP", "Ready")
                Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    steps.forEachIndexed { i, label ->
                        val (dotText, dotBg, dotFg) = when {
                            failedStep == i -> Triple("✕", palette.red, Color.White)
                            activeStep > i || failedStep > i -> Triple("✓", palette.green, Color.White)
                            activeStep == i -> Triple("…", palette.gold, Color.Black)
                            else -> Triple("${i + 1}", palette.cardAlt, palette.muted)
                        }
                        Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.width(64.dp)) {
                            Box(
                                Modifier.size(26.dp).clip(CircleShape).background(dotBg).border(1.dp, palette.border, CircleShape),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(dotText, color = dotFg, fontSize = 11.sp, fontWeight = FontWeight.Black)
                            }
                            Spacer(Modifier.height(3.dp))
                            Text(label, color = palette.text, fontSize = 9.5.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                        }
                        if (i < steps.size - 1) {
                            Box(Modifier.weight(1f).height(1.dp).background(palette.border))
                        }
                    }
                }
                Spacer(Modifier.height(10.dp))
                if (rec == null) {
                    Text("No VPN test or run recorded yet. Save a profile and click Test.", color = palette.muted, fontSize = 12.5.sp)
                } else {
                    val statusLabel = when {
                        isOk -> "CONNECTED"
                        isBusy -> "RUNNING..."
                        else -> "FAILED"
                    }
                    val statusCol = when {
                        isOk -> palette.green
                        isBusy -> palette.gold
                        else -> palette.red
                    }
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Box(Modifier.clip(RoundedCornerShape(999.dp)).background(statusCol.copy(alpha = 0.16f)).padding(horizontal = 9.dp, vertical = 3.dp)) {
                            Text(statusLabel, color = statusCol, fontSize = 10.5.sp, fontWeight = FontWeight.ExtraBold)
                        }
                        Text(rec.profileName.ifBlank { rec.profileId.ifBlank { rec.status } }, color = palette.text, fontSize = 12.5.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                        if (rec.at > 0) Text(whenFmt.format(Date(rec.at)), color = palette.muted, fontSize = 10.5.sp)
                    }
                    Spacer(Modifier.height(6.dp))
                    Text(rec.message.ifBlank { if (isOk) "Tunnel verified." else "Check log below." }, color = palette.text, fontSize = 12.5.sp)
                    Spacer(Modifier.height(8.dp))
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("IP Before: ${rec.ipBefore?.display() ?: "--"}", color = palette.muted, fontSize = 12.sp)
                        Text("IP After: ${rec.ipAfter?.display() ?: "--"}", color = palette.muted, fontSize = 12.sp)
                        if (rec.durationMs > 0) Text("Duration: ${rec.durationMs / 1000}s", color = palette.muted, fontSize = 12.sp)
                        if (rec.runUrl.isNotBlank()) {
                            Text(
                                "Open GitHub Run ↗",
                                color = palette.gold,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Bold,
                                modifier = Modifier.clickable { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(rec.runUrl))) }
                            )
                        }
                    }
                    if (rec.logTail.isNotBlank()) {
                        Spacer(Modifier.height(8.dp))
                        HubSecondaryButton(if (showLog) "Hide runner log tail" else "Show runner log tail", palette, modifier = Modifier.fillMaxWidth()) {
                            showLog = !showLog
                        }
                        if (showLog) {
                            Spacer(Modifier.height(6.dp))
                            Box(
                                Modifier.fillMaxWidth().heightIn(max = 220.dp).verticalScroll(rememberScrollState())
                                    .clip(RoundedCornerShape(10.dp)).background(palette.cardAlt).border(1.dp, palette.border, RoundedCornerShape(10.dp)).padding(10.dp)
                            ) {
                                Text(rec.logTail, color = palette.muted, fontSize = 10.5.sp)
                            }
                        }
                    }
                    if (isBusy) {
                        Spacer(Modifier.height(8.dp))
                        HubSecondaryButton("Refresh status", palette, modifier = Modifier.fillMaxWidth(), onClick = onRefreshVpn)
                    }
                }
            }
        }

        item {
            HubCard(palette = palette) {
                HubSectionHeader("🌐 Proxy", badge = "HTTP / HTTPS / SOCKS5", palette = palette)
                Text("PROTOCOL", color = palette.muted, fontSize = 10.sp, fontWeight = FontWeight.ExtraBold)
                Spacer(Modifier.height(4.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("http", "https", "socks5").forEach { pr ->
                        HubPill(pr.uppercase(), pxProto == pr, palette) { pxProto = pr }
                    }
                }
                Spacer(Modifier.height(8.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubInput(pxHost, { pxHost = it }, "Proxy Host", palette, placeholder = "host", modifier = Modifier.weight(2f))
                    HubInput(pxPort, { pxPort = it.filter { c -> c.isDigit() } }, "Port", palette, placeholder = "8080", modifier = Modifier.weight(1f))
                }
                Spacer(Modifier.height(6.dp))
                HubInput(pxUser, { pxUser = it }, "Username", palette)
                Spacer(Modifier.height(6.dp))
                HubInput(pxPass, { pxPass = it }, "Password", palette, password = true)
                Spacer(Modifier.height(8.dp))
                HubInput(quickTxt, { quickTxt = it }, "Quick Paste (host:port:user:pass or user:pass@host:port)", palette, placeholder = "host:port:user:pass")
                Spacer(Modifier.height(6.dp))
                HubSecondaryButton("Parse Quick Paste", palette, modifier = Modifier.fillMaxWidth()) {
                    val parsed = parseProxyQuick(quickTxt, pxProto)
                    if (parsed == null) {
                        onNotify("Invalid proxy format. Use host:port:user:pass or user:pass@host:port")
                    } else {
                        pxProto = parsed.protocol
                        pxHost = parsed.host
                        pxPort = parsed.port
                        pxUser = parsed.username
                        pxPass = parsed.password
                        onNotify("Parsed proxy: ${parsed.protocol}://${parsed.host}:${parsed.port}")
                    }
                }
                Spacer(Modifier.height(10.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubSecondaryButton("Save Proxy Only", palette, modifier = Modifier.weight(1f)) {
                        if (pxHost.isBlank() || pxPort.isBlank()) {
                            onNotify("Proxy Host and Port are both required (or paste into Quick Paste)")
                        } else {
                            onSaveProxy(ParsedProxy(pxProto, pxHost.trim(), pxPort.trim(), pxUser.trim(), pxPass.trim()), false)
                        }
                    }
                    HubGoldButton("Save & Use Proxy Mode", palette, modifier = Modifier.weight(1f)) {
                        if (pxHost.isBlank() || pxPort.isBlank()) {
                            onNotify("Proxy Host and Port are both required (or paste into Quick Paste)")
                        } else {
                            onSaveProxy(ParsedProxy(pxProto, pxHost.trim(), pxPort.trim(), pxUser.trim(), pxPass.trim()), true)
                        }
                    }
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

    var selectedSecretKey by remember { mutableStateOf("ADOBE_EMAIL") }
    var secretVal by remember { mutableStateOf("") }
    var pushingSecrets by remember { mutableStateOf(false) }

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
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
                Spacer(Modifier.height(8.dp))
                HubGoldButton("💰 Sync Live Earnings Now", palette, greenStyle = true, modifier = Modifier.fillMaxWidth()) {
                    onTriggerWorkflow("stock-earnings.yml", mapOf("site_filter" to siteFilter))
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
                HubSectionHeader("🔑 Push Repository Secrets", badge = "SealedBox", palette = palette)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AppCatalog.secretKeys.forEach { sk ->
                        HubPill(sk, selectedSecretKey == sk, palette) { selectedSecretKey = sk }
                    }
                }
                Spacer(Modifier.height(8.dp))
                HubInput(secretVal, { secretVal = it }, "Value for $selectedSecretKey", palette, password = true)
                Spacer(Modifier.height(8.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubGoldButton(if (pushingSecrets) "Pushing..." else "Encrypt & Push", palette, enabled = !pushingSecrets, modifier = Modifier.weight(1f)) {
                        scope.launch {
                            pushingSecrets = true
                            runCatching {
                                val cnt = ApiClient.pushGhSecrets(settings, mapOf(selectedSecretKey to secretVal))
                                secretVal = ""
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
    }
}
