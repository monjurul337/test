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
import androidx.compose.foundation.shape.RoundedCornerShape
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
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.*

@Composable
fun ScheduleTab(
    palette: HubPalette,
    scheduleEnabled: Boolean,
    scheduleTime: String,
    dailyLimit: Int,
    queueItems: List<QueueItem>,
    onSave: (Boolean, String, Int) -> Unit
) {
    val pendingList = remember(queueItems) { queueItems.filter { it.status == "pending" || it.status == "partial_failed" } }
    val pendingCount = pendingList.size
    var enabled by remember(scheduleEnabled) { mutableStateOf(scheduleEnabled) }
    var timeTxt by remember(scheduleTime) { mutableStateOf(scheduleTime) }
    var limitTxt by remember(dailyLimit) { mutableStateOf(dailyLimit.toString()) }
    var rangeDays by remember { mutableStateOf(6) }
    var dayOffset by remember { mutableIntStateOf(0) }

    val tz = remember { TimeZone.getTimeZone("Asia/Dhaka") }
    val cal = remember { Calendar.getInstance(tz) }
    val monthTitle = remember { SimpleDateFormat("MMMM yyyy", Locale.US).apply { timeZone = tz }.format(cal.time) }
    val daysInMonth = remember { cal.getActualMaximum(Calendar.DAY_OF_MONTH) }
    val todayDay = remember { cal.get(Calendar.DAY_OF_MONTH) }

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
                HubSectionHeader("📅 Schedule Calendar · Daily $timeTxt BDT", badge = "Dhaka GMT+6", palette = palette)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubPill("<", false, palette) { dayOffset = (dayOffset - rangeDays).coerceAtLeast(0) }
                    HubPill("Today", dayOffset == 0, palette) { dayOffset = 0 }
                    HubPill(">", false, palette) { dayOffset += rangeDays }
                    listOf(3, 6, 9, 14).forEach { d ->
                        HubPill("${d}D Plan", rangeDays == d, palette) { rangeDays = d }
                    }
                }
                Spacer(Modifier.height(8.dp))
                val perDay = (limitTxt.toIntOrNull() ?: dailyLimit).coerceIn(1, 30)
                val dateFmt = remember { SimpleDateFormat("EEE, MMM d", Locale.US).apply { timeZone = tz } }
                Spacer(Modifier.height(6.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubPill("🎄 Christmas · Upload Early", true, palette) {}
                    HubPill("🎆 New Year · Upload Early", true, palette) {}
                    HubPill("❤️ Valentine's · 60d Lead", false, palette) {}
                }
                Spacer(Modifier.height(10.dp))
                for (i in 0 until rangeDays) {
                    val dayOff = dayOffset + i
                    val startIdx = dayOff * perDay
                    val batch = if (startIdx < pendingList.size) pendingList.subList(startIdx, minOf(startIdx + perDay, pendingList.size)) else emptyList()
                    val dayCal = Calendar.getInstance(tz).apply { add(Calendar.DAY_OF_MONTH, dayOff) }
                    val dayNum = dayCal.get(Calendar.DAY_OF_MONTH)
                    val isToday = dayOff == 0
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 5.dp)
                            .clip(RoundedCornerShape(14.dp))
                            .background(if (isToday) palette.goldSoft else palette.cardAlt)
                            .border(1.dp, if (isToday) palette.gold else palette.border, RoundedCornerShape(14.dp))
                            .padding(10.dp)
                    ) {
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Box(modifier = Modifier.size(30.dp).clip(RoundedCornerShape(8.dp)).background(palette.gold), contentAlignment = Alignment.Center) {
                                    Text("$dayNum", color = Color.Black, fontWeight = FontWeight.Black, fontSize = 13.sp)
                                }
                                Column {
                                    Text(if (isToday) "${dateFmt.format(dayCal.time)} · TODAY" else dateFmt.format(dayCal.time), color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 12.sp)
                                    Text("Daily Auto-Upload · $timeTxt BDT", color = palette.muted, fontSize = 10.sp)
                                }
                            }
                            Text("${batch.size} / $perDay slots", color = palette.gold, fontWeight = FontWeight.Black, fontSize = 12.sp)
                        }
                        Spacer(Modifier.height(6.dp))
                        for (slot in 0 until minOf(perDay, 5)) {
                            val qi = batch.getOrNull(slot)
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(vertical = 2.dp)
                                    .clip(RoundedCornerShape(9.dp))
                                    .background(palette.card)
                                    .border(1.dp, palette.border, RoundedCornerShape(9.dp))
                                    .padding(horizontal = 9.dp, vertical = 6.dp),
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Text(
                                    if (qi != null) "SLOT #${slot + 1} · ${qi.title.ifBlank { qi.fileName }}" else "SLOT #${slot + 1} · Open",
                                    color = if (qi != null) palette.text else palette.muted,
                                    fontSize = 11.sp,
                                    fontWeight = if (qi != null) FontWeight.Bold else FontWeight.Normal,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f)
                                )
                                Text(if (qi != null) qi.contentType else "OPEN", color = if (qi != null) palette.green else palette.gold, fontSize = 10.sp, fontWeight = FontWeight.ExtraBold)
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
    vpnMode: String,
    vpnConfigText: String,
    ovpnUser: String,
    ovpnPass: String,
    proxyServer: String,
    proxyUser: String,
    proxyPass: String,
    lastTest: VpnLastTest?,
    onSave: (String, String, String, String, String, String, String) -> Unit,
    onTestVpn: () -> Unit
) {
    val ctx = LocalContext.current
    var mode by remember(vpnMode) { mutableStateOf(vpnMode) }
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
                cfg = ctx.contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() } ?: cfg
            }
        }
    }

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            HubCard(palette = palette) {
                HubSectionHeader("🧪 Live Test & Tunnel Status", badge = if (lastTest?.ok == true) "Connected" else "Idle", palette = palette)
                if (lastTest != null) {
                    Text("IP: ${lastTest.ip} (${lastTest.country.ifBlank { "Unknown" }})", color = palette.text, fontWeight = FontWeight.Bold, fontSize = 13.sp)
                    Text("Mode: ${lastTest.mode} · Tested: ${lastTest.testedAt.take(19)}", color = palette.muted, fontSize = 11.sp)
                } else {
                    Text("No VPN test recorded yet. Tap Test VPN below.", color = palette.muted, fontSize = 12.sp)
                }
            }
        }
        item {
            HubCard(palette = palette) {
                HubSectionHeader("🔐 VPN & Proxy Profile", badge = mode.uppercase(), palette = palette)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("direct" to "Direct", "openvpn" to "OpenVPN", "wireguard" to "WireGuard", "proxy" to "Proxy").forEach { (id, lbl) ->
                        HubPill(lbl, mode == id, palette, onClick = { mode = id })
                    }
                }
                Spacer(Modifier.height(10.dp))
                HubSecondaryButton("📂 Browse .ovpn / .conf File", palette, modifier = Modifier.fillMaxWidth()) {
                    cfgPicker.launch(arrayOf("*/*"))
                }
                Spacer(Modifier.height(8.dp))
                HubInput(cfg, { cfg = it }, "Paste WireGuard (.conf) or OpenVPN (.ovpn) config", palette, minLines = 5, maxLines = 10)
                Spacer(Modifier.height(8.dp))
                HubInput(oUsr, { oUsr = it }, "OpenVPN Username (optional)", palette)
                Spacer(Modifier.height(6.dp))
                HubInput(oPwd, { oPwd = it }, "OpenVPN Password (optional)", palette, password = true)
                Spacer(Modifier.height(12.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    HubGoldButton("Save Profile", palette, modifier = Modifier.weight(1f)) { onSave(mode, cfg, oUsr, oPwd, pSrv, pUsr, pPwd) }
                    HubSecondaryButton("Test Active", palette, modifier = Modifier.weight(1f), onClick = onTestVpn)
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
                    HubSecondaryButton("Save Proxy Only", palette, modifier = Modifier.weight(1f)) { onSave(mode, cfg, oUsr, oPwd, pSrv, pUsr, pPwd) }
                    HubGoldButton("Save & Use Proxy", palette, modifier = Modifier.weight(1f)) { mode = "proxy"; onSave("proxy", cfg, oUsr, oPwd, pSrv, pUsr, pPwd) }
                }
            }
        }
    }
}

