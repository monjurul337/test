package com.stockcontentstudio.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.DarkMode
import androidx.compose.material.icons.rounded.LightMode
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.LocalTextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsControllerCompat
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
                // Web panel body font is Inter; every plain Text() inherits it.
                CompositionLocalProvider(
                    LocalTextStyle provides TextStyle(fontFamily = InterFontFamily, color = palette.text)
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
    var loading by remember { mutableStateOf(false) }

    var queueItems by remember { mutableStateOf<List<QueueItem>>(emptyList()) }
    var siteEarnings by remember { mutableStateOf<List<SiteEarning>>(emptyList()) }
    var recentSales by remember { mutableStateOf<List<SaleItem>>(emptyList()) }
    var dailyPoints by remember { mutableStateOf<List<DailyPoint>>(emptyList()) }
    var bestSellers by remember { mutableStateOf<List<SaleItem>>(emptyList()) }
    var payments by remember { mutableStateOf<List<PaymentItem>>(emptyList()) }
    var byContentType by remember { mutableStateOf<Map<String, Pair<Double, Int>>>(emptyMap()) }
    var portfolioBySite by remember { mutableStateOf<Map<String, Triple<Int, Int, Int>>>(emptyMap()) }
    var portfolioItems by remember { mutableStateOf<List<PortfolioItem>>(emptyList()) }
    var lockedSites by remember { mutableStateOf<Set<String>>(emptySet()) }
    var formatRules by remember { mutableStateOf<Map<String, Boolean>>(AppCatalog.defaultFormatRules) }
    var scheduleEnabled by remember { mutableStateOf(true) }
    var scheduleTime by remember { mutableStateOf("10:00") }
    var dailyLimit by remember { mutableStateOf(5) }
    var vpnState by remember { mutableStateOf(VpnState()) }
    var ghRuns by remember { mutableStateOf<List<GhRun>>(emptyList()) }
    var sessionStatus by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var savedSecretNames by remember { mutableStateOf<List<String>>(emptyList()) }

    fun notify(msg: String) {
        scope.launch { snackbarHostState.showSnackbar(msg) }
    }

    fun refreshAll() {
        scope.launch {
            loading = true
            runCatching {
                queueItems = ApiClient.fetchAllQueues(settings)
                val eb = ApiClient.fetchEarningsBundle(settings)
                siteEarnings = eb.sites
                recentSales = eb.sales
                dailyPoints = eb.daily
                bestSellers = eb.bestSellers
                payments = eb.payments
                byContentType = eb.byContentType
                portfolioBySite = eb.portfolioBySite
                portfolioItems = eb.portfolioItems
                runCatching { vpnState = ApiClient.fetchVpn(settings) }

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
                    savedSecretNames = ApiClient.listGhSecrets(settings)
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
            Column(modifier = Modifier.fillMaxWidth().background(palette.bg)) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .statusBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        MjBrandBadge(34)
                        Text(
                            text = when (selectedTab) {
                                "home" -> "Dashboard"
                                "earnings" -> "Earnings"
                                "queue" -> "Upload Queue"
                                "schedule" -> "Schedule Calendar"
                                "matrix" -> "Platform Matrix"
                                "vpn" -> "VPN & Proxy"
                                "control" -> "GitHub Control"
                                else -> "Dashboard"
                            },
                            color = palette.text,
                            fontFamily = OutfitFontFamily,
                            fontSize = 20.sp,
                            fontWeight = FontWeight.ExtraBold
                        )
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                        IconButton(onClick = { onSettingsChange(settings.copy(darkMode = !settings.darkMode)) }) {
                            Icon(
                                imageVector = if (settings.darkMode) Icons.Rounded.LightMode else Icons.Rounded.DarkMode,
                                contentDescription = "Theme",
                                tint = palette.gold
                            )
                        }
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(if (loading) palette.gold.copy(alpha = 0.14f) else palette.green.copy(alpha = 0.14f))
                                .padding(horizontal = 10.dp, vertical = 6.dp)
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                                Box(Modifier.size(8.dp).clip(CircleShape).background(if (loading) palette.gold else palette.green))
                                Text(if (loading) "Sync" else "LIVE", color = if (loading) palette.gold else palette.green, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                        IconButton(onClick = { refreshAll() }) {
                            Icon(
                                imageVector = Icons.Rounded.Refresh,
                                contentDescription = "Refresh",
                                tint = palette.text
                            )
                        }
                    }
                }
                HorizontalDivider(color = palette.border, thickness = 1.5.dp)
            }
        },
        bottomBar = { FloatingPillNavBar(selectedTab = selectedTab, palette = palette, onSelect = { selectedTab = it }) }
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
                    onOpenEarnings = { selectedTab = "earnings" },
                    onOpenSchedule = { selectedTab = "schedule" }
                )
                "earnings" -> EarningsTab(
                    palette = palette,
                    settings = settings,
                    siteEarnings = siteEarnings.filter { it.id !in lockedSites },
                    recentSales = recentSales,
                    dailyPoints = dailyPoints,
                    bestSellers = bestSellers,
                    payments = payments,
                    byContentType = byContentType,
                    portfolioBySite = portfolioBySite,
                    portfolioItems = portfolioItems,
                    onNotify = { notify(it) }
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
                    queueItems = queueItems,
                    onSave = { en, tm, lim ->
                        scheduleEnabled = en; scheduleTime = tm; dailyLimit = lim
                        scope.launch {
                            val body = JSONObject().apply {
                                put("scheduleEnabled", en); put("scheduleTime", tm); put("dailyLimit", lim)
                            }.toString()
                            val ok = ApiClient.fbPatch(settings, "dashboardSettings", body)
                            notify(if (ok) "✅ Schedule saved ($tm Dhaka, $lim/day)" else "Failed to save schedule")
                        }
                    },
                    onReschedule = { item, newDateIso ->
                        scope.launch {
                            val body = JSONObject().apply {
                                put("scheduledDate", "${newDateIso}T${scheduleTime}:00+06:00")
                            }.toString()
                            val ok = ApiClient.fbPatch(settings, "${item.queueNode}/${item.id}", body)
                            notify(if (ok) "📅 Rescheduled to $newDateIso" else "Reschedule failed")
                            if (ok) refreshAll()
                        }
                    },
                    onUnpin = { item ->
                        scope.launch {
                            val body = JSONObject().apply {
                                put("scheduledDate", ""); put("pinned", false); put("pinnedAt", JSONObject.NULL)
                            }.toString()
                            val ok = ApiClient.fbPatch(settings, "${item.queueNode}/${item.id}", body)
                            notify(if (ok) "📌 Unpinned — back to auto queue" else "Unpin failed")
                            if (ok) refreshAll()
                        }
                    },
                    onNotify = { notify(it) }
                )
                "matrix" -> MatrixTab(
                    palette = palette,
                    lockedSites = lockedSites,
                    formatRules = formatRules
                )
                "vpn" -> VpnTab(
                    palette = palette,
                    vpnState = vpnState,
                    onSaveProfile = { profile, setActive ->
                        scope.launch {
                            val ok = ApiClient.saveVpnProfile(settings, profile)
                            if (ok) {
                                // Legacy flat fields so old web/desktop still read mode/config.
                                val legacy = JSONObject().apply {
                                    put("mode", profile.type); put("config", profile.config)
                                    if (setActive) put("activeProfileId", profile.id)
                                }.toString()
                                ApiClient.fbPatch(settings, "dashboardSettings/vpn", legacy)
                                notify("✅ Saved VPN profile: ${profile.name}")
                                refreshAll()
                            } else {
                                notify("VPN profile save failed")
                            }
                        }
                    },
                    onDeleteProfile = { id ->
                        scope.launch {
                            ApiClient.deleteVpnProfile(settings, id)
                            notify("🗑️ VPN profile deleted")
                            refreshAll()
                        }
                    },
                    onActivateProfile = { id ->
                        val prof = vpnState.profiles.firstOrNull { it.id == id }
                        scope.launch {
                            ApiClient.activateVpnProfile(settings, id, prof?.type ?: "openvpn")
                            if (prof != null) {
                                val legacy = JSONObject().apply {
                                    put("mode", prof.type); put("config", prof.config)
                                }.toString()
                                ApiClient.fbPatch(settings, "dashboardSettings/vpn", legacy)
                            }
                            notify("✅ Activated ${prof?.name ?: id}")
                            refreshAll()
                        }
                    },
                    onTestProfile = { id ->
                        val prof = vpnState.profiles.firstOrNull { it.id == id }
                        scope.launch {
                            ApiClient.saveVpnTestRunning(settings, prof?.name ?: id)
                            val inputs = mutableMapOf("run_mode" to "vpn_test")
                            if (id.isNotBlank()) inputs["vpn_profile"] = id
                            val r = ApiClient.triggerGhWorkflow(settings, "stock-automation.yml", inputs)
                            notify(if (r == "OK") "🔐 VPN test triggered on GitHub!" else r)
                            refreshAll()
                        }
                    },
                    onSaveProxy = { px, activateMode ->
                        scope.launch {
                            val body = JSONObject().apply {
                                put("keepProxy", vpnState.keepProxy)
                                put("proxy", JSONObject().apply {
                                    put("protocol", px.protocol); put("host", px.host); put("port", px.port)
                                    put("server", "${px.protocol}://${px.host}:${px.port}")
                                    put("username", px.username); put("password", px.password)
                                })
                                if (activateMode) put("mode", "proxy")
                            }.toString()
                            val ok = ApiClient.fbPatch(settings, "dashboardSettings/vpn", body)
                            notify(if (ok) (if (activateMode) "✅ Proxy saved & active" else "✅ Proxy settings saved") else "Proxy save failed")
                            if (ok) refreshAll()
                        }
                    },
                    onSaveMode = { m, keepPx ->
                        scope.launch {
                            val body = JSONObject().apply {
                                put("mode", m); put("keepProxy", keepPx)
                            }.toString()
                            val ok = ApiClient.fbPatch(settings, "dashboardSettings/vpn", body)
                            notify(if (ok) "✅ VPN mode saved (${m.uppercase()})" else "VPN mode save failed")
                            if (ok) refreshAll()
                        }
                    },
                    onRefreshVpn = { refreshAll() },
                    onNotify = { notify(it) }
                )
                "control" -> ControlTab(
                    palette = palette,
                    settings = settings,
                    lockedSites = lockedSites,
                    formatRules = formatRules,
                    sessionStatus = sessionStatus,
                    ghRuns = ghRuns,
                    savedSecretNames = savedSecretNames,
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
