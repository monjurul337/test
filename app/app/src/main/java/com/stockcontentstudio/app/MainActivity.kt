package com.stockcontentstudio.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Palette
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.LifecycleOwner
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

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

            // v3.0.36 monu design system: compact typography, shapes 8/12/16/20/28,
            // light scheme surfaceVariant/onSurfaceVariant/outlineVariant/error = monu values
            MaterialTheme(
                colorScheme = if (settings.darkMode) darkColorScheme(
                    primary = palette.gold,
                    background = palette.bg,
                    surface = palette.card,
                    onBackground = palette.text,
                    onSurface = palette.text,
                    surfaceVariant = palette.cardAlt,
                    onSurfaceVariant = palette.muted,
                    outlineVariant = palette.border,
                    error = Color(0xFFEF4444)
                ) else lightColorScheme(
                    primary = palette.gold,
                    background = palette.bg,
                    surface = palette.card,
                    onBackground = palette.text,
                    onSurface = palette.text,
                    surfaceVariant = Color(0xFFE3DFF8),
                    onSurfaceVariant = Color(0xFF5F5D6B),
                    outlineVariant = Color(0xFFE4E2EF),
                    error = Color(0xFFEF4444)
                ),
                typography = HubTypography,
                shapes = HubShapes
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

@Composable
fun AutomationHubRoot(
    settings: AppSettings,
    palette: HubPalette,
    onSettingsChange: (AppSettings) -> Unit
) {
    val scope = rememberCoroutineScope()
    val snackbarHostState = remember { SnackbarHostState() }

    var selectedTab by remember { mutableStateOf("home") }
    var focusQueueItemId by remember { mutableStateOf<String?>(null) }
    var showWelcome by remember { mutableStateOf(true) }
    var loading by remember { mutableStateOf(false) }

    var queueItems by remember { mutableStateOf<List<QueueItem>>(emptyList()) }
    var siteEarnings by remember { mutableStateOf<List<SiteEarning>>(emptyList()) }
    var recentSales by remember { mutableStateOf<List<SaleItem>>(emptyList()) }
    var dailyPoints by remember { mutableStateOf<List<DailyPoint>>(emptyList()) }
    var bestSellers by remember { mutableStateOf<List<SaleItem>>(emptyList()) }
    var contentSplits by remember { mutableStateOf<List<ContentSplit>>(emptyList()) }
    var contentSplitsBySite by remember { mutableStateOf<Map<String, List<ContentSplit>>>(emptyMap()) }
    var portfolioTotals by remember { mutableStateOf(Triple(0, 0, 0)) }
    var portfolioBySite by remember { mutableStateOf<Map<String, Triple<Int, Int, Int>>>(emptyMap()) }
    var portfolioItems by remember { mutableStateOf<List<PortfolioItem>>(emptyList()) }
    var payouts by remember { mutableStateOf<List<PayoutItem>>(emptyList()) }
    var alertsUnread by remember { mutableStateOf(0) }
    var healthBad by remember { mutableStateOf(0) }
    var monthlyGoal by remember { mutableStateOf(0.0) }
    var ovpnUser by remember { mutableStateOf("") }
    var ovpnPass by remember { mutableStateOf("") }
    var vpnLastTest by remember { mutableStateOf<VpnLastTest?>(null) }
    var vpnKeepProxy by remember { mutableStateOf(false) }
    var vpnProfiles by remember { mutableStateOf<List<VpnProfileItem>>(emptyList()) }
    var lockedSites by remember { mutableStateOf<Set<String>>(emptySet()) }
    var formatRules by remember { mutableStateOf<Map<String, Boolean>>(AppCatalog.defaultFormatRules) }
    var scheduleEnabled by remember { mutableStateOf(true) }
    var scheduleTime by remember { mutableStateOf("10:00") }
    var scheduleMode by remember { mutableStateOf("exact") }
    var scheduleWinStart by remember { mutableStateOf("09:00") }
    var scheduleWinEnd by remember { mutableStateOf("14:00") }
    var dailyLimit by remember { mutableStateOf(5) }
    var vpnMode by remember { mutableStateOf("direct") }
    var vpnConfigText by remember { mutableStateOf("") }
    var proxyServer by remember { mutableStateOf("") }
    var proxyUser by remember { mutableStateOf("") }
    var proxyPass by remember { mutableStateOf("") }
    var ghRuns by remember { mutableStateOf<List<GhRun>>(emptyList()) }
    var sessionStatus by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var savedSecretNames by remember { mutableStateOf<List<String>>(emptyList()) }
    var rawBackendJson by remember { mutableStateOf("") }

    fun notify(msg: String) {
        scope.launch { snackbarHostState.showSnackbar(msg) }
    }

    fun refreshAll(silent: Boolean = false) {
        scope.launch {
            if (!silent) loading = true
            runCatching {
                coroutineScope {
                    val qDef = async { ApiClient.fetchAllQueues(settings) }
                    val ebDef = async { ApiClient.fetchEarningsBundle(settings) }
                    val dashDef = async { ApiClient.fbGet(settings, "dashboardSettings") }
                    val sessDef = async { ApiClient.fbGet(settings, "sessionCache") }
                    val hasGh = settings.ghRepo.isNotBlank() && settings.ghToken.isNotBlank()
                    val runsDef = async { if (hasGh) ApiClient.fetchGhRuns(settings) else emptyList() }
                    val secDef = async { if (hasGh) ApiClient.listGhSecrets(settings) else emptyList() }

                    queueItems = qDef.await()
                    val eb = ebDef.await()
                    rawBackendJson = eb.rawJson
                    siteEarnings = eb.sites
                    recentSales = eb.sales
                    dailyPoints = eb.daily
                    bestSellers = eb.bestSellers
                    contentSplits = eb.contentSplits
                    contentSplitsBySite = eb.contentSplitsBySite
                    portfolioTotals = eb.portfolioTotals
                    portfolioBySite = eb.portfolioBySite
                    portfolioItems = eb.portfolioItems
                    payouts = eb.payouts
                    alertsUnread = eb.alertsUnread
                    healthBad = eb.healthBad
                    monthlyGoal = eb.monthlyGoal
                    val rawDash = dashDef.await()
                if (rawDash != null) {
                    val d = JSONObject(rawDash)
                    scheduleEnabled = d.optBoolean("scheduleEnabled", true)
                    scheduleTime = d.optString("scheduleTime", "10:00").ifBlank { "10:00" }
                    scheduleMode = if (d.optString("scheduleMode", "exact").equals("random", true)) "random" else "exact"
                    scheduleWinStart = d.optString("scheduleWindowStart", "09:00").ifBlank { "09:00" }
                    scheduleWinEnd = d.optString("scheduleWindowEnd", "14:00").ifBlank { "14:00" }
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
                        vpnKeepProxy = vObj.optBoolean("keepProxy", false)
                        val pObj = vObj.optJSONObject("profiles")
                        val pList = mutableListOf<VpnProfileItem>()
                        if (pObj != null) {
                            val pks = pObj.keys()
                            while (pks.hasNext()) {
                                val pk = pks.next()
                                val pm = pObj.optJSONObject(pk) ?: continue
                                pList.add(
                                    VpnProfileItem(
                                        id = pk,
                                        name = pm.optString("name", pk),
                                        protocol = pm.optString("protocol", "wireguard"),
                                        config = pm.optString("config", "")
                                    )
                                )
                            }
                        }
                        vpnProfiles = pList
                        vpnConfigText = vObj.optString("config", "")
                        proxyServer = vObj.optString("proxyServer", "")
                        proxyUser = vObj.optString("proxyUser", "")
                        proxyPass = vObj.optString("proxyPass", "")
                        ovpnUser = vObj.optString("ovpnUser", "")
                        ovpnPass = vObj.optString("ovpnPass", "")
                        val lt = vObj.optJSONObject("lastTest")
                        vpnLastTest = if (lt != null) VpnLastTest(
                            ok = lt.optBoolean("ok", false),
                            ip = lt.optString("ip", ""),
                            country = lt.optString("country", ""),
                            mode = lt.optString("mode", ""),
                            testedAt = lt.optString("testedAt", "")
                        ) else null
                    }
                }

                val rawSess = sessDef.await()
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

                ghRuns = runsDef.await()
                savedSecretNames = secDef.await()
                }
            }.onFailure {
                notify("Sync note: ${it.message?.take(80)}")
            }
            if (!silent) loading = false
        }
    }

    LaunchedEffect(Unit) {
        delay(1300L)
        showWelcome = false
    }
    // Automatic Live Sync every 12 seconds (silent background refresh)
    LaunchedEffect(settings.firebaseUrl) {
        refreshAll(silent = false)
        while (true) {
            delay(12_000L)
            refreshAll(silent = true)
        }
    }
    // Instant Auto Live Sync whenever returning to the app
    val appCtx = LocalContext.current
    DisposableEffect(appCtx, settings.firebaseUrl) {
        val owner = appCtx as? LifecycleOwner
        val obs = LifecycleEventObserver { _, ev ->
            if (ev == Lifecycle.Event.ON_RESUME) {
                refreshAll(silent = true)
            }
        }
        owner?.lifecycle?.addObserver(obs)
        onDispose { owner?.lifecycle?.removeObserver(obs) }
    }

    Box(modifier = Modifier.fillMaxSize()) {
    Scaffold(
        containerColor = palette.bg,
        snackbarHost = { SnackbarHost(snackbarHostState) },
        topBar = {
            // v3.0.36 monu transparent TopAppBar: logo 34 at start 14, titleLarge page
            // title, labelSmall subtitle, Palette action + account switcher pill.
            // Header clock / LIVE pills removed (clock stays in hero).
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .statusBarsPadding()
                    .padding(start = 14.dp, end = 14.dp, top = 8.dp, bottom = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    MjBrandBadge(34)
                    Column {
                        Text(
                            text = when (selectedTab) {
                                "queue" -> "Upload Queue"; "earnings" -> "Earnings"
                                "schedule" -> "Schedule"; "matrix" -> "Platform Matrix"
                                "vpn" -> "VPN"; "control" -> "GitHub"; "notifications" -> "Notifications"; else -> "Dashboard"
                            },
                            color = palette.text,
                            style = MaterialTheme.typography.titleLarge
                        )
                        Text(
                            text = "MJ Content Studio · Glass",
                            color = palette.muted,
                            style = MaterialTheme.typography.labelSmall
                        )
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    IconButton(onClick = { onSettingsChange(settings.copy(darkMode = !settings.darkMode)) }) {
                        Icon(
                            imageVector = Icons.Filled.Palette,
                            contentDescription = "Theme",
                            tint = Color(0xFF5A4BDA)
                        )
                    }
                    Box(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(if (palette.isDark) palette.cardAlt else Color(0xFFE3DFF8))
                            .border(1.dp, palette.text.copy(alpha = 0.09f), CircleShape)
                            .clickable { refreshAll() }
                            .padding(horizontal = 10.dp, vertical = 6.dp)
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Box(Modifier.size(8.dp).clip(CircleShape).background(if (loading) Color(0xFFF59E0B) else Color(0xFF34D399)))
                            Text("Main Studio", color = if (palette.isDark) palette.text else Color(0xFF4A3CC0), fontSize = 11.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                        }
                    }
                }
            }
        },
        bottomBar = { FloatingPillNavBar(selectedTab = selectedTab, palette = palette, onSelect = { selectedTab = it }) }
    ) { innerPadding ->
        Box(modifier = Modifier.fillMaxSize().padding(innerPadding)) {
            AnimatedContent(
                targetState = selectedTab,
                transitionSpec = {
                    // v3.0.36 monu page transition: horizontal slide 260 + scale 0.96,
                    // direction follows nav order
                    val order = listOf("home", "earnings", "queue", "schedule", "matrix", "control", "vpn", "notifications")
                    val forward = order.indexOf(targetState) >= order.indexOf(initialState)
                    (fadeIn(animationSpec = tween(240)) +
                        slideInHorizontally(animationSpec = tween(260)) { if (forward) it / 4 else -it / 4 } +
                        scaleIn(initialScale = 0.96f, animationSpec = tween(260)))
                        .togetherWith(
                            fadeOut(animationSpec = tween(150)) +
                                slideOutHorizontally(animationSpec = tween(260)) { if (forward) -it / 4 else it / 4 }
                        )
                },
                label = "tabTransition"
            ) { currentTab ->
            when (currentTab) {
                "home" -> HomeTab(
                    palette = palette,
                    siteEarnings = siteEarnings,
                    queueItems = queueItems,
                    scheduleEnabled = scheduleEnabled,
                    scheduleTime = scheduleTime,
                    dailyLimit = dailyLimit,
                    onOpenUpload = { selectedTab = "queue" },
                    onOpenEarnings = { selectedTab = "earnings" },
                    accountName = "Main Studio",
                    lockedSites = lockedSites,
                    ghRuns = ghRuns,
                    onRunNow = {
                        scope.launch {
                            val r = ApiClient.triggerGhWorkflow(
                                settings, "stock-automation.yml",
                                mapOf("max_files" to dailyLimit.toString(), "force_run" to "true", "site_filter" to "all")
                            )
                            notify(if (r == "OK") "🚀 Upload automation triggered!" else r)
                            if (r == "OK") ghRuns = ApiClient.fetchGhRuns(settings)
                        }
                    },
                    onOpenControl = { selectedTab = "control" },
                    onOpenSchedule = { selectedTab = "schedule" },
                    alertsUnread = alertsUnread,
                    healthBad = healthBad,
                    monthlyGoal = monthlyGoal,
                    recentSales = recentSales,
                    dailyPoints = dailyPoints,
                    onToggleSchedule = {
                        val next = !scheduleEnabled
                        scheduleEnabled = next
                        scope.launch {
                            val ok = ApiClient.fbPatch(
                                settings,
                                "dashboardSettings",
                                JSONObject().put("scheduleEnabled", next).toString()
                            )
                            notify(if (ok) (if (next) "⏰ Auto-Schedule ON" else "⏸ Auto-Schedule OFF") else "Failed to toggle schedule")
                        }
                    }
                )
                "earnings" -> EarningsTab(
                    palette = palette,
                    siteEarnings = siteEarnings.filter { it.id !in lockedSites },
                    recentSales = recentSales,
                    dailyPoints = dailyPoints,
                    bestSellers = bestSellers,
                    contentSplits = contentSplits,
                    contentSplitsBySite = contentSplitsBySite,
                    portfolioTotals = portfolioTotals,
                    portfolioBySite = portfolioBySite,
                    portfolioItems = portfolioItems,
                    payouts = payouts,
                    monthlyGoal = monthlyGoal
                )
                "queue" -> QueueTab(
                    palette = palette,
                    settings = settings,
                    queueItems = queueItems,
                    lockedSites = lockedSites,
                    formatRules = formatRules,
                    focusItemId = focusQueueItemId,
                    onConsumeFocusItem = { focusQueueItemId = null },
                    onRefresh = { refreshAll() },
                    onNotify = { notify(it) },
                    onSaveGeminiKeys = { keys ->
                        onSettingsChange(settings.copy(geminiApiKey = keys))
                        notify("🔑 Saved Gemini Multi-Key Pool")
                    }
                )
                "schedule" -> ScheduleTab(
                    palette = palette,
                    settings = settings,
                    scheduleEnabled = scheduleEnabled,
                    scheduleMode = scheduleMode,
                    scheduleTime = scheduleTime,
                    scheduleWinStart = scheduleWinStart,
                    scheduleWinEnd = scheduleWinEnd,
                    dailyLimit = dailyLimit,
                    queueItems = queueItems,
                    onSave = { en, sMode, tm, ws, we, lim ->
                        scheduleEnabled = en; scheduleMode = sMode; scheduleTime = tm; scheduleWinStart = ws; scheduleWinEnd = we; dailyLimit = lim
                        scope.launch {
                            val body = JSONObject().apply {
                                put("scheduleEnabled", en)
                                put("scheduleMode", sMode)
                                put("scheduleTime", tm)
                                put("scheduleWindowStart", ws)
                                put("scheduleWindowEnd", we)
                                put("dailyLimit", lim)
                            }.toString()
                            val ok = ApiClient.fbPatch(settings, "dashboardSettings", body)
                            notify(if (ok) (if (sMode == "random") "🎲 Random window saved ($ws–$we)" else "🎯 Exact schedule saved ($tm)") else "Failed to save schedule")
                        }
                    },
                    onRefresh = { refreshAll() },
                    onNotify = { notify(it) },
                    onQueueForDate = { isoDate ->
                        selectedTab = "queue"
                        notify("📅 Upload files in Queue for $isoDate")
                    },
                    onOpenQueueItem = { itemId ->
                        focusQueueItemId = itemId
                        selectedTab = "queue"
                    }
                )
                "notifications" -> NotificationsTab(
                    palette = palette,
                    settings = settings,
                    queueItems = queueItems,
                    ghRuns = ghRuns,
                    onOpenTab = { selectedTab = it },
                    onNotify = { notify(it) }
                )
                "vpn" -> VpnTab(
                    palette = palette,
                    settings = settings,
                    vpnMode = vpnMode,
                    vpnKeepProxy = vpnKeepProxy,
                    vpnProfiles = vpnProfiles,
                    vpnConfigText = vpnConfigText,
                    ovpnUser = ovpnUser,
                    ovpnPass = ovpnPass,
                    proxyServer = proxyServer,
                    proxyUser = proxyUser,
                    proxyPass = proxyPass,
                    lastTest = vpnLastTest,
                    onSave = { m, keepPx, profName, cfgTxt, oUsr, oPwd, pSrv, pUsr, pPwd ->
                        vpnMode = m; vpnKeepProxy = keepPx; vpnConfigText = cfgTxt; ovpnUser = oUsr; ovpnPass = oPwd; proxyServer = pSrv; proxyUser = pUsr; proxyPass = pPwd
                        scope.launch {
                            val body = JSONObject().apply {
                                put("mode", m); put("keepProxy", keepPx); put("config", cfgTxt); put("ovpnUser", oUsr); put("ovpnPass", oPwd)
                                put("proxyServer", pSrv); put("proxyUser", pUsr); put("proxyPass", pPwd)
                            }.toString()
                            val ok = ApiClient.fbPatch(settings, "dashboardSettings/vpn", body)
                            if (profName.isNotBlank() && cfgTxt.isNotBlank()) {
                                val safeId = profName.trim().replace(Regex("[^a-zA-Z0-9_-]"), "_")
                                val pBody = JSONObject().apply {
                                    put("name", profName.trim()); put("protocol", m); put("config", cfgTxt); put("updatedAt", System.currentTimeMillis())
                                }.toString()
                                ApiClient.fbPut(settings, "dashboardSettings/vpn/profiles/$safeId", pBody)
                            }
                            notify(if (ok) "✅ VPN profile saved ($m)" else "VPN save failed")
                            refreshAll()
                        }
                    },
                    onActivateProfile = { prof ->
                        vpnMode = prof.protocol.lowercase(); vpnConfigText = prof.config
                        scope.launch {
                            val body = JSONObject().apply {
                                put("mode", prof.protocol.lowercase()); put("config", prof.config); put("activeProfile", prof.id)
                            }.toString()
                            ApiClient.fbPatch(settings, "dashboardSettings/vpn", body)
                            notify("✅ Activated ${prof.name}")
                            refreshAll()
                        }
                    },
                    onDeleteProfile = { profId ->
                        scope.launch {
                            ApiClient.fbDelete(settings, "dashboardSettings/vpn/profiles/$profId")
                            notify("🗑️ Deleted profile")
                            refreshAll()
                        }
                    },
                    onTestVpn = {
                        scope.launch {
                            val r = ApiClient.triggerGhWorkflow(settings, "stock-automation.yml", mapOf("run_mode" to "vpn_test", "force_run" to "true"))
                            notify(if (r == "OK") "🔐 VPN test triggered on GitHub!" else r)
                        }
                    }
                )
                "control", "matrix" -> ControlTab(
                    palette = palette,
                    settings = settings,
                    lockedSites = lockedSites,
                    formatRules = formatRules,
                    sessionStatus = sessionStatus,
                    ghRuns = ghRuns,
                    savedSecretNames = savedSecretNames,
                    rawBackendJson = rawBackendJson,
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
                    onRefreshRuns = { scope.launch { ghRuns = ApiClient.fetchGhRuns(settings) } },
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
                                        put("name", nm); put("value", c.optString("value", "")); put("domain", dm)
                                        put("path", c.optString("path", "/")); put("secure", c.optBoolean("secure", false))
                                        put("httpOnly", c.optBoolean("httpOnly", false)); put("sameSite", c.optString("sameSite", ""))
                                    })
                                }
                                if (cleaned.length() == 0) throw RuntimeException("No valid cookies found")
                                val payload = JSONObject().apply {
                                    put("importedCookies", cleaned); put("source", "cookie_editor_panel")
                                    put("updatedAt", java.time.Instant.now().toString())
                                }
                                if (!ApiClient.fbPut(settings, "sessionCache/$siteId", payload.toString())) throw RuntimeException("Firebase write failed")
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
                    },
                    onNotify = { notify(it) },
                    onSecretsChanged = {
                        scope.launch { savedSecretNames = ApiClient.listGhSecrets(settings) }
                    }
                )
            }
            }
        }
    }
    if (showWelcome) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(androidx.compose.ui.graphics.Color.Black.copy(alpha = 0.74f))
                .clickable(enabled = false) {},
            contentAlignment = Alignment.Center
        ) {
            Column(
                modifier = Modifier
                    .width(284.dp)
                    .clip(androidx.compose.foundation.shape.RoundedCornerShape(28.dp))
                    .background(palette.card)
                    .border(1.dp, palette.gold.copy(alpha = 0.30f), androidx.compose.foundation.shape.RoundedCornerShape(28.dp))
                    .padding(horizontal = 26.dp, vertical = 30.dp),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Box(
                    modifier = Modifier
                        .size(80.dp)
                        .clip(androidx.compose.foundation.shape.RoundedCornerShape(22.dp))
                        .background(
                            androidx.compose.ui.graphics.Brush.linearGradient(
                                listOf(
                                    androidx.compose.ui.graphics.Color(0xFF5A4BDA),
                                    androidx.compose.ui.graphics.Color(0xFFA89CFE),
                                    androidx.compose.ui.graphics.Color(0xFF22D3EE)
                                )
                            )
                        )
                        .padding(2.5.dp),
                    contentAlignment = Alignment.Center
                ) {
                    MjBrandBadge(74)
                }
                Spacer(Modifier.height(16.dp))
                Row(
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(palette.cardAlt)
                        .padding(horizontal = 11.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(6.dp)
                            .clip(CircleShape)
                            .background(androidx.compose.ui.graphics.Color(0xFF22D3EE))
                    )
                    Text(
                        "STUDIO READY",
                        color = palette.gold,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.ExtraBold,
                        letterSpacing = 1.2.sp
                    )
                }
                Spacer(Modifier.height(10.dp))
                Text(
                    "MJ Content Studio",
                    color = palette.text,
                    fontSize = 21.sp,
                    fontWeight = FontWeight.ExtraBold
                )
                Spacer(Modifier.height(4.dp))
                Text(
                    "Unified Microstock Automation",
                    color = palette.muted,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium
                )
                Spacer(Modifier.height(20.dp))
                LinearProgressIndicator(
                    color = palette.gold,
                    trackColor = palette.cardAlt,
                    modifier = Modifier.width(172.dp).height(4.dp).clip(CircleShape)
                )
            }
        }
    }
    }

}
