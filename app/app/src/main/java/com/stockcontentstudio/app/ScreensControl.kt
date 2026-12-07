package com.stockcontentstudio.app

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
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
    pendingCount: Int,
    onSave: (Boolean, String, Int) -> Unit
) {
    var enabled by remember(scheduleEnabled) { mutableStateOf(scheduleEnabled) }
    var timeTxt by remember(scheduleTime) { mutableStateOf(scheduleTime) }
    var limitTxt by remember(dailyLimit) { mutableStateOf(dailyLimit.toString()) }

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
                OutlinedTextField(value = timeTxt, onValueChange = { timeTxt = it }, label = { Text("Daily Run Time (24h HH:MM, e.g. 10:00)") }, modifier = Modifier.fillMaxWidth(), singleLine = true)
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(value = limitTxt, onValueChange = { limitTxt = it.filter { ch -> ch.isDigit() } }, label = { Text("Daily Batch Limit (1 - 30 files/run)") }, modifier = Modifier.fillMaxWidth(), singleLine = true)
                Spacer(Modifier.height(12.dp))
                Button(
                    onClick = { onSave(enabled, timeTxt.trim().ifBlank { "10:00" }, (limitTxt.toIntOrNull() ?: 5).coerceIn(1, 30)) },
                    modifier = Modifier.fillMaxWidth(),
                    colors = ButtonDefaults.buttonColors(containerColor = palette.gold, contentColor = Color.Black),
                    shape = RoundedCornerShape(12.dp)
                ) { Text("Save Schedule Settings", fontWeight = FontWeight.ExtraBold) }
            }
        }

        item {
            HubCard(palette = palette) {
                Text("📅 $monthTitle · Auto-Run Calendar", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Text("Highlighted days show active Dhaka schedule ($timeTxt).", color = palette.muted, fontSize = 11.sp)
                Spacer(Modifier.height(10.dp))
                (1..daysInMonth).chunked(7).forEach { week ->
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        week.forEach { d ->
                            val isToday = d == todayDay
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(34.dp)
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(if (isToday) palette.gold else if (enabled && d >= todayDay) palette.goldSoft else palette.cardAlt)
                                    .border(1.dp, if (isToday) palette.gold else palette.border, RoundedCornerShape(8.dp)),
                                contentAlignment = Alignment.Center
                            ) {
                                Text("$d", color = if (isToday) Color.Black else palette.text, fontSize = 12.sp, fontWeight = if (isToday) FontWeight.ExtraBold else FontWeight.SemiBold)
                            }
                        }
                        repeat(7 - week.size) { Spacer(Modifier.weight(1f)) }
                    }
                    Spacer(Modifier.height(6.dp))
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
    proxyServer: String,
    proxyUser: String,
    proxyPass: String,
    onSave: (String, String, String, String, String) -> Unit,
    onTestVpn: () -> Unit
) {
    var mode by remember(vpnMode) { mutableStateOf(vpnMode) }
    var cfg by remember(vpnConfigText) { mutableStateOf(vpnConfigText) }
    var pSrv by remember(proxyServer) { mutableStateOf(proxyServer) }
    var pUsr by remember(proxyUser) { mutableStateOf(proxyUser) }
    var pPwd by remember(proxyPass) { mutableStateOf(proxyPass) }

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            HubCard(palette = palette) {
                Text("🔐 VPN & Proxy Profile", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("direct" to "Direct", "openvpn" to "OpenVPN", "wireguard" to "WireGuard", "proxy" to "Proxy").forEach { (id, lbl) ->
                        FilterChip(selected = mode == id, onClick = { mode = id }, label = { Text(lbl) })
                    }
                }
                Spacer(Modifier.height(10.dp))
                if (mode == "openvpn" || mode == "wireguard") {
                    OutlinedTextField(value = cfg, onValueChange = { cfg = it }, label = { Text("Paste .ovpn / WireGuard .conf") }, modifier = Modifier.fillMaxWidth(), minLines = 5, maxLines = 10)
                } else if (mode == "proxy") {
                    OutlinedTextField(value = pSrv, onValueChange = { pSrv = it }, label = { Text("Proxy Server (http://host:port)") }, modifier = Modifier.fillMaxWidth(), singleLine = true)
                    Spacer(Modifier.height(6.dp))
                    OutlinedTextField(value = pUsr, onValueChange = { pUsr = it }, label = { Text("Username") }, modifier = Modifier.fillMaxWidth(), singleLine = true)
                    Spacer(Modifier.height(6.dp))
                    OutlinedTextField(value = pPwd, onValueChange = { pPwd = it }, label = { Text("Password") }, modifier = Modifier.fillMaxWidth(), singleLine = true, visualTransformation = PasswordVisualTransformation())
                }
                Spacer(Modifier.height(12.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(
                        onClick = { onSave(mode, cfg, pSrv, pUsr, pPwd) },
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(containerColor = palette.gold, contentColor = Color.Black),
                        shape = RoundedCornerShape(12.dp)
                    ) { Text("Save VPN", fontWeight = FontWeight.ExtraBold) }
                    OutlinedButton(onClick = onTestVpn, modifier = Modifier.weight(1f), shape = RoundedCornerShape(12.dp)) {
                        Text("Test VPN", fontWeight = FontWeight.Bold)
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
                Text("🔒 Platform Account Locks", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Text("Lock sites you don't use — completely skipped in uploads & earnings.", color = palette.muted, fontSize = 11.sp)
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AppCatalog.platforms.forEach { p ->
                        val locked = p.id in lockedSites
                        FilterChip(selected = !locked, onClick = { onToggleLock(p.id) }, label = { Text("${p.name} ${if (locked) "🔒" else "🔓"}", fontSize = 11.sp) })
                    }
                }
                HorizontalDivider(modifier = Modifier.padding(vertical = 10.dp), color = palette.border)
                Text("🎛️ Marketplace Format Toggles", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 14.sp)
                Text("Turn ON whenever Shutterstock Vector or Freepik Video reopens.", color = palette.muted, fontSize = 11.sp)
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    val ssVecOn = formatRules["shutterstock_VECTOR"] != false
                    val fpVidOn = formatRules["freepik_VIDEO"] != false
                    FilterChip(selected = ssVecOn, onClick = { onToggleFormat("shutterstock_VECTOR") }, label = { Text("Shutterstock · Vector ${if (ssVecOn) "✅ ON" else "⏸ OFF"}", fontSize = 11.sp) })
                    FilterChip(selected = fpVidOn, onClick = { onToggleFormat("freepik_VIDEO") }, label = { Text("Freepik · Video ${if (fpVidOn) "✅ ON" else "⏸ OFF"}", fontSize = 11.sp) })
                }
            }
        }

        item {
            HubCard(palette = palette) {
                Text("⚡ GitHub Workflow Controls", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(value = ghRepo, onValueChange = { ghRepo = it }, label = { Text("GitHub Repo (owner/repo)") }, modifier = Modifier.fillMaxWidth(), singleLine = true)
                Spacer(Modifier.height(6.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(value = ghBranch, onValueChange = { ghBranch = it }, label = { Text("Branch") }, modifier = Modifier.weight(1f), singleLine = true)
                    OutlinedTextField(value = maxFiles, onValueChange = { maxFiles = it.filter { c -> c.isDigit() } }, label = { Text("Max Files") }, modifier = Modifier.weight(1f), singleLine = true)
                }
                Spacer(Modifier.height(6.dp))
                OutlinedTextField(value = ghToken, onValueChange = { ghToken = it }, label = { Text("GitHub PAT Token") }, modifier = Modifier.fillMaxWidth(), singleLine = true, visualTransformation = PasswordVisualTransformation())
                Spacer(Modifier.height(8.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(
                        onClick = { onSaveSettings(settings.copy(ghRepo = ghRepo, ghBranch = ghBranch, ghToken = ghToken)) },
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(containerColor = palette.gold, contentColor = Color.Black),
                        shape = RoundedCornerShape(12.dp)
                    ) { Text("Save GitHub Config", fontWeight = FontWeight.ExtraBold, fontSize = 12.sp) }
                    OutlinedButton(onClick = onRefreshRuns, shape = RoundedCornerShape(12.dp)) { Text("Refresh", fontSize = 12.sp) }
                }
                Spacer(Modifier.height(10.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("all", "adobe", "shutterstock", "pond5", "freepik", "vecteezy", "istock").forEach { sf ->
                        FilterChip(selected = siteFilter == sf, onClick = { siteFilter = sf }, label = { Text(sf.uppercase(), fontSize = 10.sp) })
                    }
                }
                Spacer(Modifier.height(10.dp))
                Button(
                    onClick = { onTriggerWorkflow("stock-automation.yml", mapOf("max_files" to maxFiles.ifBlank { "5" }, "force_run" to "true", "site_filter" to siteFilter)) },
                    modifier = Modifier.fillMaxWidth(),
                    colors = ButtonDefaults.buttonColors(containerColor = palette.gold, contentColor = Color.Black),
                    shape = RoundedCornerShape(12.dp)
                ) { Text("🚀 Run Upload Automation Now", fontWeight = FontWeight.ExtraBold) }
                Spacer(Modifier.height(6.dp))
                Button(
                    onClick = { onTriggerWorkflow("stock-earnings.yml", mapOf("site_filter" to siteFilter)) },
                    modifier = Modifier.fillMaxWidth(),
                    colors = ButtonDefaults.buttonColors(containerColor = palette.green, contentColor = Color.White),
                    shape = RoundedCornerShape(12.dp)
                ) { Text("💰 Sync Live Earnings Now", fontWeight = FontWeight.ExtraBold) }
            }
        }

        item {
            HubCard(palette = palette) {
                Text("🔑 Push Repository Secrets (SealedBox)", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Text("Encrypted locally and pushed to GitHub Actions Secrets.", color = palette.muted, fontSize = 11.sp)
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AppCatalog.secretKeys.forEach { sk ->
                        FilterChip(selected = selectedSecretKey == sk, onClick = { selectedSecretKey = sk }, label = { Text(sk, fontSize = 10.sp) })
                    }
                }
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(
                    value = secretVal,
                    onValueChange = { secretVal = it },
                    label = { Text("Value for $selectedSecretKey") },
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                    visualTransformation = PasswordVisualTransformation()
                )
                Spacer(Modifier.height(8.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(
                        enabled = !pushingSecrets,
                        onClick = {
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
                        },
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(containerColor = palette.gold, contentColor = Color.Black),
                        shape = RoundedCornerShape(12.dp)
                    ) { Text(if (pushingSecrets) "Pushing..." else "Encrypt & Push", fontWeight = FontWeight.ExtraBold, fontSize = 12.sp) }
                    OutlinedButton(onClick = onSecretsChanged, shape = RoundedCornerShape(12.dp)) { Text("Load Saved", fontSize = 12.sp) }
                }
                if (savedSecretNames.isNotEmpty()) {
                    Spacer(Modifier.height(8.dp))
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        savedSecretNames.forEach { nm ->
                            AssistChip(
                                onClick = {
                                    scope.launch {
                                        if (ApiClient.deleteGhSecret(settings, nm)) {
                                            onNotify("🗑️ Deleted secret $nm")
                                            onSecretsChanged()
                                        }
                                    }
                                },
                                label = { Text(nm, fontSize = 10.sp) },
                                trailingIcon = { Icon(Icons.Rounded.Delete, contentDescription = "Delete", tint = palette.red, modifier = Modifier.size(14.dp)) }
                            )
                        }
                    }
                }
            }
        }

        item {
            HubCard(palette = palette) {
                Text("🔐 Import Own Session Cookies (Cookie-Editor JSON)", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Text("Chrome -> Cookie-Editor -> Export JSON -> Paste below. Bot saves encrypted session in Firebase & skips login.", color = palette.muted, fontSize = 11.sp)
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AppCatalog.platforms.forEach { pl ->
                        val st = sessionStatus[pl.id] ?: "No session"
                        FilterChip(selected = sessSite == pl.id, onClick = { sessSite = pl.id }, label = { Text("${pl.shortCode}: $st", fontSize = 10.sp) })
                    }
                }
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(
                    value = sessJson,
                    onValueChange = { sessJson = it },
                    label = { Text("Paste Cookie-Editor JSON for ${sessSite.uppercase()}") },
                    modifier = Modifier.fillMaxWidth(),
                    minLines = 3,
                    maxLines = 6
                )
                Spacer(Modifier.height(8.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(
                        onClick = {
                            if (sessJson.isNotBlank()) {
                                onImportSession(sessSite, sessJson)
                                sessJson = ""
                            }
                        },
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(containerColor = palette.gold, contentColor = Color.Black),
                        shape = RoundedCornerShape(12.dp)
                    ) { Text("💾 Save & Import Session", fontWeight = FontWeight.ExtraBold, fontSize = 12.sp) }
                    if ((sessionStatus[sessSite] ?: "No session") != "No session") {
                        OutlinedButton(onClick = { onClearSession(sessSite) }, shape = RoundedCornerShape(12.dp)) {
                            Text("Clear", color = palette.red, fontSize = 12.sp)
                        }
                    }
                }
            }
        }

        if (ghRuns.isNotEmpty()) {
            item {
                HubCard(palette = palette) {
                    Text("📋 Recent GitHub Runs", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                    Spacer(Modifier.height(8.dp))
                    ghRuns.take(6).forEach { r ->
                        Row(modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                            Column(modifier = Modifier.weight(1f).clickable {
                                if (r.htmlUrl.isNotBlank()) ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(r.htmlUrl)))
                            }) {
                                Text(r.name, color = palette.text, fontWeight = FontWeight.Bold, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text("${r.status} ${r.conclusion}".trim(), color = palette.muted, fontSize = 11.sp)
                            }
                            if (r.status == "in_progress" || r.status == "queued") {
                                TextButton(onClick = { onCancelRun(r.id) }) {
                                    Text("Cancel", color = palette.red, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                }
                            }
                        }
                    }
                }
            }
        }

        item {
            HubCard(palette = palette) {
                Text("🧩 Platform Compatibility Matrix", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Spacer(Modifier.height(8.dp))
                AppCatalog.contentTypes.forEach { ct ->
                    Text("${ct.label}: ${ct.supported.joinToString(", ") { it.uppercase() }}", color = palette.muted, fontSize = 11.sp, modifier = Modifier.padding(vertical = 2.dp))
                }
            }
        }

        item {
            HubCard(palette = palette) {
                Text("⚙️ Firebase, R2 & Gemini API", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(value = fbUrl, onValueChange = { fbUrl = it }, label = { Text("Firebase RTDB URL") }, modifier = Modifier.fillMaxWidth(), singleLine = true)
                Spacer(Modifier.height(6.dp))
                OutlinedTextField(value = fbSec, onValueChange = { fbSec = it }, label = { Text("Firebase Secret (optional)") }, modifier = Modifier.fillMaxWidth(), singleLine = true, visualTransformation = PasswordVisualTransformation())
                Spacer(Modifier.height(6.dp))
                OutlinedTextField(value = r2Url, onValueChange = { r2Url = it }, label = { Text("Cloudflare R2 Worker URL") }, modifier = Modifier.fillMaxWidth(), singleLine = true)
                Spacer(Modifier.height(6.dp))
                OutlinedTextField(value = r2Tok, onValueChange = { r2Tok = it }, label = { Text("R2 Auth Token") }, modifier = Modifier.fillMaxWidth(), singleLine = true, visualTransformation = PasswordVisualTransformation())
                Spacer(Modifier.height(6.dp))
                OutlinedTextField(value = gemKey, onValueChange = { gemKey = it }, label = { Text("Gemini API Key (AI Metadata)") }, modifier = Modifier.fillMaxWidth(), singleLine = true, visualTransformation = PasswordVisualTransformation())
                Spacer(Modifier.height(10.dp))
                Button(
                    onClick = { onSaveSettings(settings.copy(firebaseUrl = fbUrl, firebaseSecret = fbSec, r2WorkerUrl = r2Url, r2AuthToken = r2Tok, geminiApiKey = gemKey)) },
                    modifier = Modifier.fillMaxWidth(),
                    colors = ButtonDefaults.buttonColors(containerColor = palette.gold, contentColor = Color.Black),
                    shape = RoundedCornerShape(12.dp)
                ) { Text("Save API Configuration", fontWeight = FontWeight.ExtraBold) }
            }
        }
    }
}
