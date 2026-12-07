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
    val ctx = LocalContext.current
    val pendingList = remember(queueItems) { queueItems.filter { it.status == "pending" || it.status == "partial_failed" } }
    val pendingCount = pendingList.size
    var enabled by remember(scheduleEnabled) { mutableStateOf(scheduleEnabled) }
    var timeTxt by remember(scheduleTime) { mutableStateOf(scheduleTime) }
    var limitTxt by remember(dailyLimit) { mutableStateOf(dailyLimit.toString()) }
    var rangeDays by remember { mutableStateOf(6) }
    var dayOffset by remember { mutableIntStateOf(0) }

    val tz = remember { TimeZone.getTimeZone("Asia/Dhaka") }
    val dateFmt = remember { SimpleDateFormat("EEE, MMM d", Locale.US).apply { timeZone = tz } }
    val startCal = remember(dayOffset) { Calendar.getInstance(tz).apply { add(Calendar.DAY_OF_MONTH, dayOffset) } }
    val endCal = remember(dayOffset, rangeDays) { Calendar.getInstance(tz).apply { add(Calendar.DAY_OF_MONTH, dayOffset + rangeDays - 1) } }
    val rangeLabel = "${dateFmt.format(startCal.time)} – ${dateFmt.format(endCal.time)} · $timeTxt BDT"

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            HubCard(palette = palette) {
                HubSectionHeader("📅 Schedule Calendar", badge = "$pendingCount pending", palette = palette)
                Text(rangeLabel, color = palette.muted, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold)
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubPill("<", false, palette) { dayOffset = (dayOffset - rangeDays).coerceAtLeast(0) }
                    HubPill("Today", dayOffset == 0, palette) { dayOffset = 0 }
                    HubPill(">", false, palette) { dayOffset += rangeDays }
                    HubPill("📅 Jump to Date", false, palette) {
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
                Spacer(Modifier.height(8.dp))
                val perDay = (limitTxt.toIntOrNull() ?: dailyLimit).coerceIn(1, 30)
                val isoFmt = remember { SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { timeZone = tz } }
                val byDate = remember(pendingList) {
                    val m = mutableMapOf<String, MutableList<QueueItem>>()
                    pendingList.forEach { qi ->
                        val sd = qi.scheduledDate.trim().take(10)
                        if (sd.length == 10) m.getOrPut(sd) { mutableListOf() }.add(qi)
                    }
                    m
                }
                val autoPool = remember(pendingList) { pendingList.filter { it.scheduledDate.trim().length < 10 } }
                val dayBatches = remember(dayOffset, rangeDays, perDay, byDate, autoPool) {
                    val res = mutableMapOf<String, List<QueueItem>>()
                    var cur = 0
                    for (d in 0 until (dayOffset + rangeDays)) {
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
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    HubPill("🎄 Christmas · Upload Early", true, palette) {}
                    HubPill("🎆 New Year · Upload Early", true, palette) {}
                    HubPill("❤️ Valentine's · 60d Lead", false, palette) {}
                }
                Spacer(Modifier.height(10.dp))
                for (i in 0 until rangeDays) {
                    val dayOff = dayOffset + i
                    val dayCalTmp = Calendar.getInstance(tz).apply { add(Calendar.DAY_OF_MONTH, dayOff) }
                    val batch = dayBatches[isoFmt.format(dayCalTmp.time)] ?: emptyList()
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
    var mode by remember(vpnMode) { mutableStateOf(vpnMode) }
    var keepProxy by remember(vpnKeepProxy) { mutableStateOf(vpnKeepProxy) }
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
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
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
