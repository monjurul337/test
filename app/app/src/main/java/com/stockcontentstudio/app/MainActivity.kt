package com.stockcontentstudio.app

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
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
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsControllerCompat
import coil.compose.AsyncImage
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.util.*

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)

        setContent {
            val ctx = LocalContext.current
            var settings by remember { mutableStateOf(PrefsStore.load(ctx)) }
            val palette = remember(settings.darkMode) { hubPalette(settings.darkMode) }

            LaunchedEffect(settings.darkMode) {
                val ctrl = WindowInsetsControllerCompat(window, window.decorView)
                ctrl.isAppearanceLightStatusBars = !settings.darkMode
                ctrl.isAppearanceLightNavigationBars = !settings.darkMode
            }

            MaterialTheme(
                colorScheme = if (settings.darkMode) darkColorScheme(
                    primary = palette.gold,
                    background = palette.bg,
                    surface = palette.card,
                    onBackground = palette.text,
                    onSurface = palette.text
                ) else lightColorScheme(
                    primary = palette.gold,
                    background = palette.bg,
                    surface = palette.card,
                    onBackground = palette.text,
                    onSurface = palette.text
                )
            ) {
                AutomationHubRoot(
                    settings = settings,
                    palette = palette,
                    onSettingsChange = { updated ->
                        settings = updated
                        PrefsStore.save(ctx, updated)
                    }
                )
            }
        }
    }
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

@Composable
fun AutomationHubRoot(
    settings: AppSettings,
    palette: HubPalette,
    onSettingsChange: (AppSettings) -> Unit
) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val snackbarHostState = remember { SnackbarHostState() }

    var selectedTab by remember { mutableStateOf("home") }
    var loading by remember { mutableStateOf(false) }

    var queueItems by remember { mutableStateOf<List<QueueItem>>(emptyList()) }
    var siteEarnings by remember { mutableStateOf<List<SiteEarning>>(emptyList()) }
    var recentSales by remember { mutableStateOf<List<SaleItem>>(emptyList()) }
    var lockedSites by remember { mutableStateOf<Set<String>>(emptySet()) }
    var formatRules by remember { mutableStateOf<Map<String, Boolean>>(AppCatalog.defaultFormatRules) }
    var scheduleEnabled by remember { mutableStateOf(true) }
    var scheduleTime by remember { mutableStateOf("10:00") }
    var dailyLimit by remember { mutableStateOf(5) }
    var vpnMode by remember { mutableStateOf("direct") }
    var vpnConfigText by remember { mutableStateOf("") }
    var proxyServer by remember { mutableStateOf("") }
    var proxyUser by remember { mutableStateOf("") }
    var proxyPass by remember { mutableStateOf("") }
    var ghRuns by remember { mutableStateOf<List<GhRun>>(emptyList()) }
    var sessionStatus by remember { mutableStateOf<Map<String, String>>(emptyMap()) }

    fun notify(msg: String) {
        scope.launch { snackbarHostState.showSnackbar(msg) }
    }

    fun refreshAll() {
        scope.launch {
            loading = true
            runCatching {
                queueItems = ApiClient.fetchAllQueues(settings)
                val (earns, sales) = ApiClient.fetchEarnings(settings)
                siteEarnings = earns
                recentSales = sales

                val rawDash = ApiClient.fbGet(settings, "dashboardSettings")
                if (rawDash != null) {
                    val d = JSONObject(rawDash)
                    scheduleEnabled = d.optBoolean("scheduleEnabled", true)
                    scheduleTime = d.optString("scheduleTime", "10:00").ifBlank { "10:00" }
                    dailyLimit = d.optInt("dailyLimit", 5).coerceIn(1, 30)

                    val lObj = d.optJSONObject("lockedSites")
                    val lSet = mutableSetOf<String>()
                    if (lObj != null) {
                        val ks = lObj.keys()
                        while (ks.hasNext()) {
                            val k = ks.next()
                            if (lObj.optBoolean(k, false)) lSet.add(k.lowercase())
                        }
                    }
                    lockedSites = lSet

                    val fObj = d.optJSONObject("platformFormatRules")
                    val fMap = AppCatalog.defaultFormatRules.toMutableMap()
                    if (fObj != null) {
                        val ks = fObj.keys()
                        while (ks.hasNext()) {
                            val k = ks.next()
                            fMap[k] = fObj.optBoolean(k, true)
                        }
                    }
                    formatRules = fMap

                    val vObj = d.optJSONObject("vpn")
                    if (vObj != null) {
                        vpnMode = vObj.optString("mode", "direct")
                        vpnConfigText = vObj.optString("config", "")
                        proxyServer = vObj.optString("proxyServer", "")
                        proxyUser = vObj.optString("proxyUser", "")
                        proxyPass = vObj.optString("proxyPass", "")
                    }
                }
                val rawSess = ApiClient.fbGet(settings, "sessionCache")
                val sMap = mutableMapOf<String, String>()
                if (rawSess != null) {
                    val sObj = JSONObject(rawSess)
                    AppCatalog.platforms.forEach { pl ->
                        val rec = sObj.optJSONObject(pl.id)
                        if (rec != null) {
                            val hasBlob = rec.optString("blob", "").isNotBlank()
                            val imp = rec.optJSONArray("importedCookies")
                            sMap[pl.id] = when {
                                hasBlob -> "🔐 Encrypted"
                                imp != null && imp.length() > 0 -> "📥 ${imp.length()} cookies"
                                else -> "No session"
                            }
                        }
                    }
                }
                sessionStatus = sMap
                if (settings.ghRepo.isNotBlank() && settings.ghToken.isNotBlank()) {
                    ghRuns = ApiClient.fetchGhRuns(settings)
                }
            }.onFailure {
                notify("Sync note: ${it.message?.take(80)}")
            }
            loading = false
        }
    }

    LaunchedEffect(settings.firebaseUrl) { refreshAll() }

    Scaffold(
        containerColor = palette.bg,
        snackbarHost = { SnackbarHost(snackbarHostState) },
        topBar = {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(palette.bg)
                    .statusBarsPadding()
                    .padding(horizontal = 16.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    MjBrandBadge(34)
                    Column {
                        Text(
                            text = HUB_TABS.firstOrNull { it.id == selectedTab }?.label ?: "Dashboard",
                            color = palette.text,
                            fontSize = 17.sp,
                            fontWeight = FontWeight.ExtraBold
                        )
                        Text(
                            text = "Automation Hub · Native",
                            color = palette.muted,
                            fontSize = 11.sp
                        )
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    IconButton(onClick = { onSettingsChange(settings.copy(darkMode = !settings.darkMode)) }) {
                        Icon(
                            imageVector = if (settings.darkMode) Icons.Rounded.LightMode else Icons.Rounded.DarkMode,
                            contentDescription = "Theme",
                            tint = palette.gold
                        )
                    }
                    Box(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(palette.card)
                            .border(1.dp, palette.border, CircleShape)
                            .clickable { refreshAll() }
                            .padding(horizontal = 10.dp, vertical = 6.dp)
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                            Box(Modifier.size(8.dp).clip(CircleShape).background(if (loading) palette.gold else palette.green))
                            Text(if (loading) "Sync" else "LIVE", color = palette.text, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }
        },
        bottomBar = {
            FloatingPillNavBar(selectedTab = selectedTab, palette = palette, onSelect = { selectedTab = it })
        }
    ) { innerPadding ->
        Box(modifier = Modifier.fillMaxSize().padding(innerPadding)) {
            when (selectedTab) {
                "home" -> HomeTab(
                    palette = palette,
                    siteEarnings = siteEarnings.filter { it.id !in lockedSites },
                    queueItems = queueItems,
                    scheduleEnabled = scheduleEnabled,
                    scheduleTime = scheduleTime,
                    dailyLimit = dailyLimit,
                    onOpenUpload = { selectedTab = "queue" },
                    onOpenEarnings = { selectedTab = "earnings" }
                )
                "earnings" -> EarningsTab(
                    palette = palette,
                    siteEarnings = siteEarnings.filter { it.id !in lockedSites },
                    recentSales = recentSales
                )
                "queue" -> QueueTab(
                    palette = palette,
                    settings = settings,
                    queueItems = queueItems,
                    lockedSites = lockedSites,
                    formatRules = formatRules,
                    onRefresh = { refreshAll() },
                    onNotify = { notify(it) }
                )
                "schedule" -> ScheduleTab(
                    palette = palette,
                    scheduleEnabled = scheduleEnabled,
                    scheduleTime = scheduleTime,
                    dailyLimit = dailyLimit,
                    pendingCount = queueItems.count { it.status == "pending" || it.status == "partial_failed" },
                    onSave = { en, tm, lim ->
                        scheduleEnabled = en
                        scheduleTime = tm
                        dailyLimit = lim
                        scope.launch {
                            val body = JSONObject().apply {
                                put("scheduleEnabled", en)
                                put("scheduleTime", tm)
                                put("dailyLimit", lim)
                            }.toString()
                            val ok = ApiClient.fbPatch(settings, "dashboardSettings", body)
                            notify(if (ok) "✅ Schedule saved ($tm Dhaka, $lim/day)" else "Failed to save schedule")
                        }
                    }
                )
                "vpn" -> VpnTab(
                    palette = palette,
                    vpnMode = vpnMode,
                    vpnConfigText = vpnConfigText,
                    proxyServer = proxyServer,
                    proxyUser = proxyUser,
                    proxyPass = proxyPass,
                    onSave = { m, cfgTxt, pSrv, pUsr, pPwd ->
                        vpnMode = m; vpnConfigText = cfgTxt; proxyServer = pSrv; proxyUser = pUsr; proxyPass = pPwd
                        scope.launch {
                            val body = JSONObject().apply {
                                put("mode", m)
                                put("config", cfgTxt)
                                put("proxyServer", pSrv)
                                put("proxyUser", pUsr)
                                put("proxyPass", pPwd)
                            }.toString()
                            val ok = ApiClient.fbPut(settings, "dashboardSettings/vpn", body)
                            notify(if (ok) "✅ VPN profile saved ($m)" else "VPN save failed")
                        }
                    },
                    onTestVpn = {
                        scope.launch {
                            val r = ApiClient.triggerGhWorkflow(settings, "stock-automation.yml", mapOf("run_mode" to "vpn_test", "force_run" to "true"))
                            notify(if (r == "OK") "🔐 VPN test triggered on GitHub!" else r)
                        }
                    }
                )
                "control" -> ControlTab(
                    palette = palette,
                    settings = settings,
                    lockedSites = lockedSites,
                    formatRules = formatRules,
                    sessionStatus = sessionStatus,
                    ghRuns = ghRuns,
                    onSaveSettings = { s ->
                        onSettingsChange(s)
                        notify("✅ Saved permanently to device")
                        refreshAll()
                    },
                    onToggleLock = { siteId ->
                        val next = lockedSites.toMutableSet()
                        if (siteId in next) next.remove(siteId) else next.add(siteId)
                        lockedSites = next
                        scope.launch {
                            val obj = JSONObject()
                            next.forEach { obj.put(it, true) }
                            ApiClient.fbPut(settings, "dashboardSettings/lockedSites", obj.toString())
                            notify(if (siteId in next) "🔒 $siteId locked" else "🔓 $siteId unlocked")
                        }
                    },
                    onToggleFormat = { key ->
                        val next = formatRules.toMutableMap()
                        val nv = next[key] == false
                        next[key] = nv
                        if (key == "freepik_VIDEO") next["freepik_MOTION"] = nv
                        formatRules = next
                        scope.launch {
                            val obj = JSONObject()
                            next.forEach { (k, v) -> obj.put(k, v) }
                            ApiClient.fbPut(settings, "dashboardSettings/platformFormatRules", obj.toString())
                            notify(if (nv) "✅ Enabled $key" else "⏸ Paused $key")
                        }
                    },
                    onTriggerWorkflow = { wf, inputs ->
                        scope.launch {
                            val r = ApiClient.triggerGhWorkflow(settings, wf, inputs)
                            notify(if (r == "OK") "🚀 Triggered $wf!" else r)
                            if (r == "OK") ghRuns = ApiClient.fetchGhRuns(settings)
                        }
                    },
                    onCancelRun = { runId ->
                        scope.launch {
                            val ok = ApiClient.cancelGhRun(settings, runId)
                            notify(if (ok) "🛑 Cancelled run #$runId" else "Cancel failed")
                            ghRuns = ApiClient.fetchGhRuns(settings)
                        }
                    },
                    onRefreshRuns = {
                        scope.launch { ghRuns = ApiClient.fetchGhRuns(settings) }
                    },
                    onImportSession = { siteId, jsonRaw ->
                        scope.launch {
                            runCatching {
                                val trimmed = jsonRaw.trim()
                                val arr = if (trimmed.startsWith("{")) JSONObject(trimmed).getJSONArray("cookies") else JSONArray(trimmed)
                                val cleaned = JSONArray()
                                for (i in 0 until arr.length()) {
                                    val c = arr.optJSONObject(i) ?: continue
                                    val nm = c.optString("name", "")
                                    val dm = c.optString("domain", "")
                                    if (nm.isBlank() || dm.isBlank()) continue
                                    cleaned.put(JSONObject().apply {
                                        put("name", nm)
                                        put("value", c.optString("value", ""))
                                        put("domain", dm)
                                        put("path", c.optString("path", "/"))
                                        put("secure", c.optBoolean("secure", false))
                                        put("httpOnly", c.optBoolean("httpOnly", false))
                                        put("sameSite", c.optString("sameSite", ""))
                                    })
                                }
                                if (cleaned.length() == 0) throw RuntimeException("No valid cookies found")
                                val payload = JSONObject().apply {
                                    put("importedCookies", cleaned)
                                    put("source", "cookie_editor_panel")
                                    put("updatedAt", java.time.Instant.now().toString())
                                }
                                val ok = ApiClient.fbPut(settings, "sessionCache/$siteId", payload.toString())
                                if (!ok) throw RuntimeException("Firebase write failed")
                                notify("✅ Imported ${cleaned.length()} cookies for ${siteId.uppercase()}")
                                refreshAll()
                            }.onFailure { notify("Session import error: ${it.message}") }
                        }
                    },
                    onClearSession = { siteId ->
                        scope.launch {
                            ApiClient.fbDelete(settings, "sessionCache/$siteId")
                            notify("🗑️ Cleared ${siteId.uppercase()} session")
                            refreshAll()
                        }
                    }
                )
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
    onOpenEarnings: () -> Unit
) {
    val totalAvail = siteEarnings.sumOf { it.available }
    val pendingCnt = queueItems.count { it.status == "pending" || it.status == "partial_failed" }

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(22.dp))
                    .background(Brush.linearGradient(listOf(palette.heroStart, palette.heroEnd)))
                    .border(1.dp, Color(0x33FFC928), RoundedCornerShape(22.dp))
                    .padding(16.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(dhakaGreeting(), color = palette.gold, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        Text("Automation Hub", color = Color.White, fontSize = 21.sp, fontWeight = FontWeight.ExtraBold)
                        Text("$pendingCnt pending in queue", color = Color(0xFFBDB49B), fontSize = 12.sp)
                        Spacer(Modifier.height(12.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button(
                                onClick = onOpenUpload,
                                colors = ButtonDefaults.buttonColors(containerColor = palette.gold, contentColor = Color.Black),
                                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp),
                                shape = RoundedCornerShape(12.dp)
                            ) {
                                Text("+ Upload", fontWeight = FontWeight.ExtraBold, fontSize = 12.sp)
                            }
                            OutlinedButton(
                                onClick = onOpenEarnings,
                                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp),
                                shape = RoundedCornerShape(12.dp)
                            ) {
                                Text("Earnings", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 12.sp)
                            }
                        }
                    }
                    DhakaOrbitalClock(gold = palette.gold)
                }
                Spacer(Modifier.height(12.dp))
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(Color(0x22FFFFFF))
                        .padding(horizontal = 12.dp, vertical = 7.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = if (scheduleEnabled) "⏰ Auto: ON · $dailyLimit/day" else "⏸ Auto: OFF",
                        color = if (scheduleEnabled) Color(0xFF34D399) else Color(0xFFFBBF24),
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold
                    )
                    Text("Run: $scheduleTime Dhaka", color = Color(0xFFE5DFCE), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }

        item {
            HubCard(palette = palette) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("💰 Stock Earnings", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                    Text(
                        "Open ›",
                        color = palette.gold,
                        fontWeight = FontWeight.Bold,
                        fontSize = 12.sp,
                        modifier = Modifier.clickable { onOpenEarnings() }
                    )
                }
                Spacer(Modifier.height(10.dp))
                val visible = siteEarnings.take(4)
                visible.chunked(2).forEach { row ->
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        row.forEach { se ->
                            val pct = ((se.available / se.threshold) * 100.0).coerceIn(0.0, 100.0).toInt()
                            val pColor = AppCatalog.platforms.firstOrNull { it.id == se.id }?.color ?: palette.gold
                            Column(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(14.dp))
                                    .background(palette.cardAlt)
                                    .border(1.dp, palette.border, RoundedCornerShape(14.dp))
                                    .padding(10.dp)
                            ) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text(se.name, color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                                    Text("$pct%", color = pColor, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold)
                                }
                                Spacer(Modifier.height(4.dp))
                                Text(String.format(Locale.US, "$%.2f", se.available), color = palette.text, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold)
                                Text("${se.downloads} sales · min $${se.threshold.toInt()}", color = palette.muted, fontSize = 10.sp)
                            }
                        }
                        if (row.size == 1) Spacer(Modifier.weight(1f))
                    }
                    Spacer(Modifier.height(8.dp))
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(palette.goldSoft)
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Text("All accounts available", color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    Text(String.format(Locale.US, "$%.2f", totalAvail), color = palette.gold, fontSize = 14.sp, fontWeight = FontWeight.ExtraBold)
                }
            }
        }

        item {
            HubCard(palette = palette) {
                Text("📦 Recently Added in Queue", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Spacer(Modifier.height(8.dp))
                if (queueItems.isEmpty()) {
                    Text("No files in queue yet.", color = palette.muted, fontSize = 12.sp)
                } else {
                    queueItems.take(5).forEach { q ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 5.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(q.title.ifBlank { q.fileName }, color = palette.text, fontSize = 13.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text("${q.contentType} · ${q.targets.joinToString(", ")}", color = palette.muted, fontSize = 11.sp, maxLines = 1)
                            }
                            StatusPill(q.status, palette)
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
    recentSales: List<SaleItem>
) {
    val totalAvail = siteEarnings.sumOf { it.available }
    val totalMonth = siteEarnings.sumOf { it.month }
    val totalAll = siteEarnings.sumOf { it.total }
    val totalDl = siteEarnings.sumOf { it.downloads }

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                KpiMiniCard("Payable", String.format(Locale.US, "$%.2f", totalAvail), palette, Modifier.weight(1f))
                KpiMiniCard("This Month", String.format(Locale.US, "$%.2f", totalMonth), palette, Modifier.weight(1f))
            }
        }
        item {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                KpiMiniCard("Total Rev", String.format(Locale.US, "$%.2f", totalAll), palette, Modifier.weight(1f))
                KpiMiniCard("Downloads", "$totalDl", palette, Modifier.weight(1f))
            }
        }
        item {
            HubCard(palette = palette) {
                Text("🏦 Payout Threshold Progress", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Spacer(Modifier.height(10.dp))
                siteEarnings.forEach { se ->
                    val frac = (se.available / se.threshold).toFloat().coerceIn(0f, 1f)
                    val pColor = AppCatalog.platforms.firstOrNull { it.id == se.id }?.color ?: palette.gold
                    Column(modifier = Modifier.padding(vertical = 6.dp)) {
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                            Text(se.name, color = palette.text, fontWeight = FontWeight.Bold, fontSize = 13.sp)
                            Text(
                                String.format(Locale.US, "$%.2f / $%.0f (%d%%)", se.available, se.threshold, (frac * 100).toInt()),
                                color = palette.muted,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold
                            )
                        }
                        Spacer(Modifier.height(4.dp))
                        LinearProgressIndicator(
                            progress = { frac },
                            modifier = Modifier.fillMaxWidth().height(7.dp).clip(RoundedCornerShape(4.dp)),
                            color = pColor,
                            trackColor = palette.border
                        )
                    }
                }
            }
        }
        item {
            HubCard(palette = palette) {
                Text("🏆 Recent Sales & Best Sellers", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Spacer(Modifier.height(8.dp))
                if (recentSales.isEmpty()) {
                    Text("No sales synced yet. Tap Sync Live Earnings in Control.", color = palette.muted, fontSize = 12.sp)
                } else {
                    recentSales.take(15).forEach { s ->
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(s.title, color = palette.text, fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text("${s.platform} · ${s.date}${if (s.count > 1) " · ×${s.count}" else ""}", color = palette.muted, fontSize = 11.sp)
                            }
                            Text(String.format(Locale.US, "+$%.2f", s.amount), color = palette.green, fontWeight = FontWeight.ExtraBold, fontSize = 13.sp)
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

    val allowed = remember(contentType, isAi, lockedSites, formatRules) {
        AppCatalog.getAllowedPlatforms(contentType, isAi, lockedSites, formatRules)
    }
    var selectedTargets by remember(allowed) { mutableStateOf(allowed) }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNotEmpty()) {
            pickedUris = uris
            val firstName = queryDisplayName(ctx, uris.first())
            contentType = AppCatalog.detectContentType(firstName)
            if (title.isBlank()) title = firstName.substringBeforeLast('.').replace(Regex("[_-]+"), " ")
        }
    }

    val kwList = remember(keywordsText) { keywordsText.split(",").map { it.trim() }.filter { it.isNotEmpty() } }
    val score = remember(title, kwList) { AppCatalog.seoScore(title, kwList) }

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            HubCard(palette = palette) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text("☁️ Upload to R2 & Queue", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                    Text("SEO $score% · ${kwList.size} kw", color = if (score >= 75) palette.green else palette.gold, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                }
                Spacer(Modifier.height(10.dp))

                Button(
                    onClick = { picker.launch(arrayOf("*/*")) },
                    modifier = Modifier.fillMaxWidth(),
                    colors = ButtonDefaults.buttonColors(containerColor = palette.cardAlt, contentColor = palette.text),
                    shape = RoundedCornerShape(12.dp)
                ) {
                    Icon(Icons.Rounded.FolderOpen, contentDescription = null, tint = palette.gold, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(8.dp))
                    Text(
                        if (pickedUris.isEmpty()) "Select Files (EPS, AI, SVG, JPG, MP4, PSD)" else "${pickedUris.size} file(s) selected",
                        fontWeight = FontWeight.Bold
                    )
                }

                Spacer(Modifier.height(10.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AppCatalog.contentTypes.forEach { ct ->
                        val active = ct.id == contentType
                        FilterChip(
                            selected = active,
                            onClick = { contentType = ct.id },
                            label = { Text(ct.label, fontSize = 11.sp) }
                        )
                    }
                }

                Spacer(Modifier.height(6.dp))
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(checked = isAi, onCheckedChange = { isAi = it })
                        Text("AI Generated", color = palette.text, fontSize = 12.sp)
                    }
                    if (contentType == "VECTOR") {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Checkbox(checked = autoConvertVector, onCheckedChange = { autoConvertVector = it })
                            Text("Auto EPS 10", color = palette.text, fontSize = 12.sp)
                        }
                    }
                }

                Text("Target Marketplaces", color = palette.muted, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(4.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AppCatalog.platforms.forEach { p ->
                        val ok = p.id in allowed
                        val sel = ok && p.id in selectedTargets
                        FilterChip(
                            selected = sel,
                            enabled = ok,
                            onClick = {
                                selectedTargets = if (sel) selectedTargets - p.id else selectedTargets + p.id
                            },
                            label = {
                                val suffix = when {
                                    p.id in lockedSites -> " 🔒"
                                    AppCatalog.isFormatPaused(p.id, contentType, formatRules) -> " ⏸"
                                    p.harPending -> " (HAR)"
                                    else -> ""
                                }
                                Text("${p.name}$suffix", fontSize = 11.sp)
                            }
                        )
                    }
                }

                Spacer(Modifier.height(8.dp))
                OutlinedTextField(
                    value = title,
                    onValueChange = { title = it },
                    label = { Text("Title (Commercial SEO)") },
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true
                )
                Spacer(Modifier.height(6.dp))
                OutlinedTextField(
                    value = keywordsText,
                    onValueChange = { keywordsText = it },
                    label = { Text("Keywords (comma-separated)") },
                    modifier = Modifier.fillMaxWidth(),
                    minLines = 2,
                    maxLines = 4
                )

                Spacer(Modifier.height(10.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(
                        enabled = !aiBusy,
                        onClick = {
                            val fn = if (pickedUris.isNotEmpty()) queryDisplayName(ctx, pickedUris.first()) else title.ifBlank { "vector_design.eps" }
                            scope.launch {
                                aiBusy = true
                                runCatching {
                                    val (t, _, kws) = ApiClient.generateAiMetadata(settings, fn, contentType)
                                    title = t
                                    keywordsText = kws.joinToString(", ")
                                    onNotify("✨ Generated ${kws.size} SEO keywords")
                                }.onFailure { onNotify(it.message ?: "AI failed") }
                                aiBusy = false
                            }
                        },
                        modifier = Modifier.weight(1f),
                        shape = RoundedCornerShape(12.dp)
                    ) {
                        Text(if (aiBusy) "Generating..." else "✨ AI Metadata", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    }

                    Button(
                        enabled = !uploading && pickedUris.isNotEmpty() && selectedTargets.isNotEmpty(),
                        onClick = {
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
                                            put("fileName", fname)
                                            put("fileUrl", fileUrl)
                                            put("r2Key", r2Key)
                                            put("title", itemTitle)
                                            put("description", itemTitle)
                                            put("keywords", JSONArray(cleanKws))
                                            put("contentType", contentType)
                                            put("isAI", isAi)
                                            put("autoConvertVector", autoConvertVector)
                                            put("targets", JSONArray(selectedTargets.toList()))
                                            put("status", "pending")
                                            put("createdAt", System.currentTimeMillis())
                                        }
                                        ApiClient.fbPost(settings, ctInfo.queueNode, payload.toString())
                                        done++
                                    }.onFailure { onNotify("Upload error: ${it.message}") }
                                }
                                uploading = false
                                pickedUris = emptyList()
                                title = ""
                                keywordsText = ""
                                onNotify("✅ Queued $done file(s)!")
                                onRefresh()
                            }
                        },
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(containerColor = palette.gold, contentColor = Color.Black),
                        shape = RoundedCornerShape(12.dp)
                    ) {
                        Text(if (uploading) "Uploading..." else "Upload Queue", fontSize = 12.sp, fontWeight = FontWeight.ExtraBold)
                    }
                }
            }
        }

        item {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Text("Queue (${queueItems.size})", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                val failedItems = queueItems.filter { it.status == "failed" || it.status == "partial_failed" }
                if (failedItems.isNotEmpty()) {
                    TextButton(onClick = {
                        scope.launch {
                            failedItems.forEach { fi ->
                                ApiClient.fbPatch(settings, "${fi.queueNode}/${fi.id}", """{"status":"pending","retryCount":0}""")
                            }
                            onNotify("🔄 Reset ${failedItems.size} failed item(s)")
                            onRefresh()
                        }
                    }) {
                        Text("🔄 Retry Failed (${failedItems.size})", color = palette.gold, fontWeight = FontWeight.Bold, fontSize = 12.sp)
                    }
                }
            }
        }

        items(queueItems, key = { "${it.queueNode}_${it.id}" }) { q ->
            HubCard(palette = palette) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (q.thumbUrl.isNotBlank()) {
                        AsyncImage(
                            model = q.thumbUrl,
                            contentDescription = q.fileName,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.size(54.dp).clip(RoundedCornerShape(10.dp)).background(palette.cardAlt)
                        )
                    } else {
                        Box(
                            modifier = Modifier.size(54.dp).clip(RoundedCornerShape(10.dp)).background(palette.cardAlt),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(q.contentType.take(3), color = palette.gold, fontWeight = FontWeight.ExtraBold, fontSize = 12.sp)
                        }
                    }
                    Column(modifier = Modifier.weight(1f)) {
                        Text(q.title.ifBlank { q.fileName }, color = palette.text, fontWeight = FontWeight.Bold, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text("${q.contentType} · ${q.targets.joinToString(", ")}", color = palette.muted, fontSize = 11.sp, maxLines = 1)
                        val sc = AppCatalog.seoScore(q.title, q.keywords)
                        Text("SEO $sc% · ${q.keywords.size} kw", color = if (sc >= 75) palette.green else palette.gold, fontSize = 10.sp, fontWeight = FontWeight.SemiBold)
                    }
                    Column(horizontalAlignment = Alignment.End) {
                        StatusPill(q.status, palette)
                        Row {
                            IconButton(
                                modifier = Modifier.size(30.dp),
                                onClick = {
                                    scope.launch {
                                        ApiClient.fbPatch(settings, "${q.queueNode}/${q.id}", """{"pinned":${!q.pinned},"pinnedAt":${System.currentTimeMillis()}}""")
                                        onRefresh()
                                    }
                                }
                            ) {
                                Icon(Icons.Rounded.PushPin, contentDescription = "Pin", tint = if (q.pinned) palette.gold else palette.muted, modifier = Modifier.size(16.dp))
                            }
                            IconButton(
                                modifier = Modifier.size(30.dp),
                                onClick = {
                                    scope.launch {
                                        if (q.r2Key.isNotBlank()) ApiClient.deleteFromR2(settings, q.r2Key)
                                        ApiClient.fbDelete(settings, "${q.queueNode}/${q.id}")
                                        onNotify("🗑️ Deleted ${q.fileName}")
                                        onRefresh()
                                    }
                                }
                            ) {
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
                OutlinedTextField(
                    value = timeTxt,
                    onValueChange = { timeTxt = it },
                    label = { Text("Daily Run Time (24h HH:MM, e.g. 10:00)") },
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true
                )
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(
                    value = limitTxt,
                    onValueChange = { limitTxt = it.filter { ch -> ch.isDigit() } },
                    label = { Text("Daily Batch Limit (1 - 30 files/run)") },
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true
                )
                Spacer(Modifier.height(12.dp))
                Button(
                    onClick = { onSave(enabled, timeTxt.trim().ifBlank { "10:00" }, (limitTxt.toIntOrNull() ?: 5).coerceIn(1, 30)) },
                    modifier = Modifier.fillMaxWidth(),
                    colors = ButtonDefaults.buttonColors(containerColor = palette.gold, contentColor = Color.Black),
                    shape = RoundedCornerShape(12.dp)
                ) {
                    Text("Save Schedule Settings", fontWeight = FontWeight.ExtraBold)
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
                    OutlinedTextField(
                        value = cfg,
                        onValueChange = { cfg = it },
                        label = { Text("Paste .ovpn / WireGuard .conf") },
                        modifier = Modifier.fillMaxWidth(),
                        minLines = 5,
                        maxLines = 10
                    )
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
    onSaveSettings: (AppSettings) -> Unit,
    onToggleLock: (String) -> Unit,
    onToggleFormat: (String) -> Unit,
    onTriggerWorkflow: (String, Map<String, String>) -> Unit,
    onCancelRun: (Long) -> Unit,
    onRefreshRuns: () -> Unit,
    onImportSession: (String, String) -> Unit,
    onClearSession: (String) -> Unit
) {
    val ctx = LocalContext.current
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
                        FilterChip(
                            selected = !locked,
                            onClick = { onToggleLock(p.id) },
                            label = { Text("${p.name} ${if (locked) "🔒" else "🔓"}", fontSize = 11.sp) }
                        )
                    }
                }
                HorizontalDivider(modifier = Modifier.padding(vertical = 10.dp), color = palette.border)
                Text("🎛️ Marketplace Format Toggles", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 14.sp)
                Text("Turn ON whenever Shutterstock Vector or Freepik Video reopens.", color = palette.muted, fontSize = 11.sp)
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    val ssVecOn = formatRules["shutterstock_VECTOR"] != false
                    val fpVidOn = formatRules["freepik_VIDEO"] != false
                    FilterChip(
                        selected = ssVecOn,
                        onClick = { onToggleFormat("shutterstock_VECTOR") },
                        label = { Text("Shutterstock · Vector ${if (ssVecOn) "✅ ON" else "⏸ OFF"}", fontSize = 11.sp) }
                    )
                    FilterChip(
                        selected = fpVidOn,
                        onClick = { onToggleFormat("freepik_VIDEO") },
                        label = { Text("Freepik · Video ${if (fpVidOn) "✅ ON" else "⏸ OFF"}", fontSize = 11.sp) }
                    )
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

        if (ghRuns.isNotEmpty()) {
            item {
                HubCard(palette = palette) {
                    Text("📋 Recent GitHub Runs", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                    Spacer(Modifier.height(8.dp))
                    ghRuns.take(6).forEach { r ->
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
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
                Text("🔐 Import Own Session Cookies (Cookie-Editor JSON)", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                Text("Desktop Chrome -> Cookie-Editor -> Export JSON -> Paste below. Bot saves encrypted session in Firebase & skips login.", color = palette.muted, fontSize = 11.sp)
                Spacer(Modifier.height(8.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AppCatalog.platforms.forEach { pl ->
                        val st = sessionStatus[pl.id] ?: "No session"
                        FilterChip(
                            selected = sessSite == pl.id,
                            onClick = { sessSite = pl.id },
                            label = { Text("${pl.shortCode}: $st", fontSize = 10.sp) }
                        )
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
                    onClick = {
                        onSaveSettings(
                            settings.copy(
                                firebaseUrl = fbUrl,
                                firebaseSecret = fbSec,
                                r2WorkerUrl = r2Url,
                                r2AuthToken = r2Tok,
                                geminiApiKey = gemKey
                            )
                        )
                    },
                    modifier = Modifier.fillMaxWidth(),
                    colors = ButtonDefaults.buttonColors(containerColor = palette.gold, contentColor = Color.Black),
                    shape = RoundedCornerShape(12.dp)
                ) { Text("Save API Configuration", fontWeight = FontWeight.ExtraBold) }
            }
        }
    }
}

@Composable
fun KpiMiniCard(label: String, value: String, palette: HubPalette, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(palette.card)
            .border(1.dp, palette.border, RoundedCornerShape(16.dp))
            .padding(12.dp)
    ) {
        Text(label, color = palette.muted, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(4.dp))
        Text(value, color = palette.text, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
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

private fun queryDisplayName(ctx: android.content.Context, uri: Uri): String {
    ctx.contentResolver.query(uri, null, null, null, null)?.use { c ->
        val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
        if (idx >= 0 && c.moveToFirst()) return c.getString(idx) ?: "asset"
    }
    return uri.lastPathSegment?.substringAfterLast('/') ?: "asset"
}
