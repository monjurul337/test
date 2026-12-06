@file:OptIn(ExperimentalMaterial3Api::class)

package com.stockcontentstudio.app

import android.net.Uri
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import android.graphics.BitmapFactory
import android.media.MediaPlayer
import android.widget.MediaController
import android.widget.VideoView
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.foundation.Image
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.json.JSONObject

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val repo = StockRepository(this)
        setContent { StockContentStudioMobile(repo) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun StockContentStudioMobile(repo: StockRepository) {
    var dark by remember { mutableStateOf(repo.darkMode) }
    var tab by remember { mutableIntStateOf(0) }
    val scope = rememberCoroutineScope()

    val scheme = if (dark) {
        darkColorScheme(
            primary = Color(0xFFFFD400),
            onPrimary = Color(0xFF080808),
            secondary = Color(0xFFFFAB00),
            onSecondary = Color(0xFF080808),
            background = Color(0xFF080808),
            onBackground = Color(0xFFF5F5F5),
            surface = Color(0xFF111111),
            onSurface = Color(0xFFF5F5F5),
            surfaceVariant = Color(0xFF181818),
            onSurfaceVariant = Color(0xFF9A9A9A),
        )
    } else {
        lightColorScheme(
            primary = Color(0xFFFFAB00),
            onPrimary = Color(0xFF211D12),
            secondary = Color(0xFFFFD400),
            onSecondary = Color(0xFF211D12),
            background = Color(0xFFFFFDF6),
            onBackground = Color(0xFF211D12),
            surface = Color(0xFFFFFFFF),
            onSurface = Color(0xFF211D12),
            surfaceVariant = Color(0xFFFFF9E6),
            onSurfaceVariant = Color(0xFF8D8471),
        )
    }

    var queue by remember { mutableStateOf<List<QueueRow>>(emptyList()) }
    var earnings by remember { mutableStateOf(JSONObject()) }
    var snackbar by remember { mutableStateOf("") }

    fun refresh() = scope.launch {
        runCatching { queue = repo.fetchQueue() }
        runCatching { earnings = repo.fetchEarnings() }
    }

    LaunchedEffect(Unit) { refresh() }

    val drawerState = rememberDrawerState(DrawerValue.Closed)
    MaterialTheme(colorScheme = scheme) {
        ModalNavigationDrawer(
            drawerState = drawerState,
            drawerContent = {
                ModalDrawerSheet {
                    Spacer(Modifier.height(16.dp))
                    Text("Automation Hub", modifier = Modifier.padding(horizontal = 20.dp, vertical = 4.dp), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.ExtraBold)
                    Text("Unified Microstock Content Studio", modifier = Modifier.padding(horizontal = 20.dp, vertical = 4.dp), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    HorizontalDivider()
                    Spacer(Modifier.height(8.dp))
                    NavigationDrawerItem(label = { Text("Dashboard") }, selected = tab == 0, onClick = { tab = 0; scope.launch { drawerState.close() } }, icon = { Icon(Icons.Default.Dashboard, null) }, modifier = Modifier.padding(NavigationDrawerItemDefaults.ItemPadding))
                    NavigationDrawerItem(label = { Text("Upload Queue (${queue.size})") }, selected = tab == 1, onClick = { tab = 1; scope.launch { drawerState.close() } }, icon = { Icon(Icons.Default.CloudUpload, null) }, modifier = Modifier.padding(NavigationDrawerItemDefaults.ItemPadding))
                    NavigationDrawerItem(label = { Text("Schedule Calendar") }, selected = tab == 2, onClick = { tab = 2; scope.launch { drawerState.close() } }, icon = { Icon(Icons.Default.DateRange, null) }, modifier = Modifier.padding(NavigationDrawerItemDefaults.ItemPadding))
                    NavigationDrawerItem(label = { Text("Earnings") }, selected = tab == 3, onClick = { tab = 3; scope.launch { drawerState.close() } }, icon = { Icon(Icons.Default.AttachMoney, null) }, modifier = Modifier.padding(NavigationDrawerItemDefaults.ItemPadding))
                    NavigationDrawerItem(label = { Text("VPN Tunnel") }, selected = tab == 4, onClick = { tab = 4; scope.launch { drawerState.close() } }, icon = { Icon(Icons.Default.Lock, null) }, modifier = Modifier.padding(NavigationDrawerItemDefaults.ItemPadding))
                    NavigationDrawerItem(label = { Text("GitHub Control") }, selected = tab == 5, onClick = { tab = 5; scope.launch { drawerState.close() } }, icon = { Icon(Icons.Default.Build, null) }, modifier = Modifier.padding(NavigationDrawerItemDefaults.ItemPadding))
                }
            }
        ) {
            Scaffold(
                topBar = {
                    TopAppBar(
                        navigationIcon = { IconButton(onClick = { scope.launch { drawerState.open() } }) { Icon(Icons.Default.Menu, "Menu") } },
                        title = { Text("Automation Hub", fontWeight = FontWeight.ExtraBold) },
                        actions = {
                            IconButton(onClick = { refresh() }) { Icon(Icons.Default.Refresh, "Refresh") }
                            IconButton(onClick = { dark = !dark; repo.darkMode = dark }) {
                                Icon(if (dark) Icons.Default.LightMode else Icons.Default.DarkMode, "Theme")
                            }
                        }
                    )
                }
            ) { pad ->
                Box(Modifier.padding(pad).fillMaxSize()) {
                    when (tab) {
                        0 -> DashboardMobileTab(repo, earnings, queue.size)
                        1 -> UploadQueueMobileTab(repo, queue, onChanged = { refresh() }, onMessage = { snackbar = it })
                        2 -> ScheduleMobileTab(repo, queue)
                        3 -> EarningsMobileTab(earnings)
                        4 -> VpnMobileTab(repo)
                        5 -> GitHubMobileTab(repo)
                        6 -> SettingsMobileTab(repo, onSaved = { refresh() })
                    }
                }
            }
        }
    }
}

@Composable
fun UploadQueueMobileTab(repo: StockRepository, queue: List<QueueRow>, onChanged: () -> Unit, onMessage: (String) -> Unit) {
    val scope = rememberCoroutineScope()
    var pickedUri by remember { mutableStateOf<Uri?>(null) }
    var pickedName by remember { mutableStateOf("") }
    var contentType by remember { mutableStateOf("VIDEO") }
    var isAi by remember { mutableStateOf(false) }
    var isEditorial by remember { mutableStateOf(false) }
    var selectedPlatforms by remember { mutableStateOf(PlatformMatrix.allowedPlatforms("VIDEO", false)) }
    var title by remember { mutableStateOf("") }
    var keywords by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var pendingDelete by remember { mutableStateOf<QueueRow?>(null) }
    var playingVideo by remember { mutableStateOf<QueueRow?>(null) }
    var bulkAiBusy by remember { mutableStateOf(false) }
    var bulkAiLabel by remember { mutableStateOf("✨ Bulk AI Metadata") }
    var playingAudioId by remember { mutableStateOf<String?>(null) }
    val audioPlayer = remember { mutableStateOf<MediaPlayer?>(null) }
    DisposableEffect(Unit) {
        onDispose {
            runCatching { audioPlayer.value?.stop(); audioPlayer.value?.release() }
            audioPlayer.value = null
        }
    }

    val allowed = PlatformMatrix.allowedPlatforms(contentType, isAi)

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            pickedUri = uri
            pickedName = repo.getFileName(uri)
            contentType = PlatformMatrix.detectType(pickedName)
            selectedPlatforms = PlatformMatrix.allowedPlatforms(contentType, isAi)
        }
    }

    LazyColumn(contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item {
            OutlinedButton(onClick = { picker.launch(arrayOf("*/*")) }, modifier = Modifier.fillMaxWidth()) {
                Icon(Icons.Default.CloudUpload, null)
                Spacer(Modifier.width(8.dp))
                Text(if (pickedName.isBlank()) "Pick Stock File (Auto-Detect)" else pickedName)
            }
        }
        item {
            Text("Content Type", fontWeight = FontWeight.Bold)
            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                items(PlatformMatrix.contentTypes) { ct ->
                    FilterChip(
                        selected = contentType == ct.id,
                        onClick = {
                            contentType = ct.id
                            selectedPlatforms = PlatformMatrix.allowedPlatforms(ct.id, isAi)
                        },
                        label = { Text(ct.label) }
                    )
                }
            }
        }
        item {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                FilterChip(selected = isAi, onClick = { isAi = !isAi; selectedPlatforms = PlatformMatrix.allowedPlatforms(contentType, isAi) }, label = { Text("AI Generated") })
                FilterChip(selected = isEditorial, onClick = { isEditorial = !isEditorial }, label = { Text("Editorial") })
            }
        }
        item {
            Text("Target Platforms (Auto-Routed)", fontWeight = FontWeight.Bold)
            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                items(PlatformMatrix.platforms) { p ->
                    val ok = p.id in allowed
                    val sel = ok && p.id in selectedPlatforms
                    FilterChip(
                        selected = sel,
                        enabled = ok,
                        onClick = { selectedPlatforms = if (sel) selectedPlatforms - p.id else selectedPlatforms + p.id },
                        leadingIcon = { Icon(if (!ok) Icons.Default.Lock else if (sel) Icons.Default.Check else Icons.Default.Add, null, modifier = Modifier.size(16.dp)) },
                        label = { Text(p.name) }
                    )
                }
            }
        }
        item {
            var showKeysDialog by remember { mutableStateOf(false) }
            var keysDraft by remember { mutableStateOf("") }
            OutlinedButton(
                onClick = {
                    scope.launch {
                        keysDraft = runCatching { repo.fetchGeminiKeysRaw() }.getOrDefault("")
                        showKeysDialog = true
                    }
                },
                modifier = Modifier.fillMaxWidth()
            ) {
                Icon(Icons.Default.VpnKey, null)
                Spacer(Modifier.width(8.dp))
                Text("🔑 Manage Gemini Multiple API Keys")
            }
            if (showKeysDialog) {
                AlertDialog(
                    onDismissRequest = { showKeysDialog = false },
                    title = { Text("🔑 Gemini Multiple API Keys") },
                    text = {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text("Paste 1 or more Gemini API keys (one per line or comma-separated). Auto-rotates on 429.", style = MaterialTheme.typography.bodySmall)
                            OutlinedTextField(
                                value = keysDraft,
                                onValueChange = { keysDraft = it },
                                label = { Text("Gemini API Keys") },
                                minLines = 3,
                                maxLines = 6,
                                modifier = Modifier.fillMaxWidth()
                            )
                        }
                    },
                    confirmButton = {
                        Button(onClick = {
                            showKeysDialog = false
                            scope.launch {
                                runCatching { repo.saveGeminiKeysRaw(keysDraft) }
                                    .onSuccess { onMessage("✅ Gemini API keys saved & synced!") }
                                    .onFailure { onMessage("Save error: ${it.message}") }
                            }
                        }) { Text("Save Keys") }
                    },
                    dismissButton = { TextButton(onClick = { showKeysDialog = false }) { Text("Cancel") } }
                )
            }
            Spacer(Modifier.height(6.dp))
            OutlinedButton(
                enabled = pickedUri != null && !busy,
                onClick = {
                    val u = pickedUri
                    if (u != null) {
                        scope.launch {
                            runCatching { repo.generateAiMetadata(u, pickedName, contentType) }
                                .onSuccess { (t, _, k) -> title = t; keywords = k; onMessage("✨ AI Metadata generated!") }
                                .onFailure { onMessage("AI Error: ${it.message}") }
                        }
                    }
                },
                modifier = Modifier.fillMaxWidth()
            ) {
                Icon(Icons.Default.AutoAwesome, null)
                Spacer(Modifier.width(8.dp))
                Text("✨ Generate AI Metadata (Gemini Flash-Lite)")
            }
            Spacer(Modifier.height(8.dp))
            OutlinedTextField(value = title, onValueChange = { title = it }, label = { Text("Title") }, modifier = Modifier.fillMaxWidth())
            Spacer(Modifier.height(8.dp))
            OutlinedTextField(value = keywords, onValueChange = { keywords = it }, label = { Text("Keywords (comma separated)") }, modifier = Modifier.fillMaxWidth())
            Spacer(Modifier.height(10.dp))
            Button(
                enabled = !busy && pickedUri != null && selectedPlatforms.isNotEmpty(),
                onClick = {
                    val u = pickedUri
                    if (u != null) {
                        busy = true
                        scope.launch {
                            runCatching {
                                repo.uploadAndEnqueue(u, contentType, selectedPlatforms.toList(), title, keywords.split(",").map { it.trim() }.filter { it.isNotEmpty() }, isAi, isEditorial)
                                pickedUri = null; pickedName = ""
                                onChanged()
                            }.onFailure { onMessage(it.message ?: "Upload failed") }
                            busy = false
                        }
                    }
                },
                modifier = Modifier.fillMaxWidth()
            ) { Text(if (busy) "Uploading to R2..." else "Upload to R2 & Add to Queue") }
        }
        item {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Text("Live Stock Queue (${queue.size})", fontWeight = FontWeight.Bold)
                Button(
                    enabled = !bulkAiBusy && queue.isNotEmpty(),
                    onClick = {
                        val pending = queue.filter { it.status == "pending" }
                        val pool = pending.ifEmpty { queue }
                        val runList = pool.filter { it.title.isBlank() || it.keywordCount < 5 }
                        if (runList.isEmpty()) {
                            onMessage("✅ All ${pool.size} item(s) already have metadata — skipped!")
                        } else {
                            bulkAiBusy = true
                            bulkAiLabel = "✨ AI 0/${runList.size}..."
                            scope.launch {
                                var ok = 0
                                runCatching {
                                    runList.forEachIndexed { idx, r ->
                                        bulkAiLabel = "✨ AI ${idx + 1}/${runList.size}..."
                                        if (repo.generateAiMetadataForQueueRow(r)) ok++
                                    }
                                    onChanged()
                                    onMessage("✨ Bulk AI Metadata updated $ok/${runList.size} item(s)")
                                }.onFailure { onMessage("AI error: ${it.message}") }
                                bulkAiBusy = false
                                bulkAiLabel = "✨ Bulk AI Metadata"
                            }
                        }
                    }
                ) { Text(bulkAiLabel) }
            }
        }
        items(queue) { row ->
            val thumbUrl = row.previewUrl.ifBlank {
                row.uiThumbUrl.ifBlank {
                    val lower = row.fileUrl.lowercase()
                    if (lower.endsWith(".jpg") || lower.endsWith(".jpeg") || lower.endsWith(".png") || lower.endsWith(".webp")) row.fileUrl else ""
                }
            }
            var thumbBmp by remember(thumbUrl) { mutableStateOf<ImageBitmap?>(null) }
            LaunchedEffect(thumbUrl) {
                if (thumbUrl.isNotBlank()) {
                    thumbBmp = withContext(Dispatchers.IO) {
                        runCatching {
                            java.net.URL(thumbUrl).openStream().use { BitmapFactory.decodeStream(it)?.asImageBitmap() }
                        }.getOrNull()
                    }
                }
            }
            Card(Modifier.fillMaxWidth()) {
                Row(Modifier.padding(12.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    if (thumbBmp != null) {
                        Image(
                            bitmap = thumbBmp!!,
                            contentDescription = row.title,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.size(48.dp).clip(RoundedCornerShape(8.dp))
                        )
                    }
                    Column(Modifier.weight(1f)) {
                        Text(row.title, fontWeight = FontWeight.Bold)
                        Text("${if (row.pinned) "📌 PINNED · " else ""}${row.contentType} · ${row.status} · ${row.targets.joinToString()}", style = MaterialTheme.typography.bodySmall)
                        val fmt = row.fileFormat.ifBlank { row.fileName.substringAfterLast('.', "").uppercase() }
                        val szText = if (row.fileSize > 0L) {
                            if (row.fileSize >= 1048576L) "%.2f MB".format(row.fileSize / 1048576.0) else "%.1f KB".format(row.fileSize / 1024.0)
                        } else ""
                        val metaLine = listOf(fmt, row.artboardSize, szText).filter { it.isNotBlank() }.joinToString(" · ")
                        if (metaLine.isNotBlank()) {
                            Text(metaLine, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                    val lowerName = (row.fileName.ifBlank { row.fileUrl }).lowercase()
                    val isVideo = lowerName.endsWith(".mp4") || lowerName.endsWith(".mov") || lowerName.endsWith(".webm") || lowerName.endsWith(".m4v")
                    val isAudio = lowerName.endsWith(".mp3") || lowerName.endsWith(".wav") || lowerName.endsWith(".ogg") || lowerName.endsWith(".flac") || lowerName.endsWith(".m4a") || lowerName.endsWith(".aac")
                    if (isVideo && row.fileUrl.isNotBlank()) {
                        IconButton(onClick = { playingVideo = row }) {
                            Icon(Icons.Default.PlayArrow, "Play Video", tint = Color(0xFFFFAB00))
                        }
                    } else if (isAudio && row.fileUrl.isNotBlank()) {
                        val isThisPlaying = playingAudioId == row.id
                        IconButton(onClick = {
                            if (isThisPlaying) {
                                runCatching { audioPlayer.value?.stop(); audioPlayer.value?.release() }
                                audioPlayer.value = null
                                playingAudioId = null
                            } else {
                                runCatching { audioPlayer.value?.stop(); audioPlayer.value?.release() }
                                audioPlayer.value = null
                                playingAudioId = row.id
                                scope.launch(Dispatchers.IO) {
                                    runCatching {
                                        val mp = MediaPlayer().apply {
                                            setDataSource(row.fileUrl)
                                            setOnCompletionListener {
                                                playingAudioId = null
                                                release()
                                                audioPlayer.value = null
                                            }
                                            prepare()
                                            start()
                                        }
                                        audioPlayer.value = mp
                                    }.onFailure {
                                        playingAudioId = null
                                        withContext(Dispatchers.Main) { onMessage("Audio play failed") }
                                    }
                                }
                            }
                        }) {
                            Icon(if (isThisPlaying) Icons.Default.Stop else Icons.Default.PlayArrow, if (isThisPlaying) "Stop Audio" else "Play Audio", tint = Color(0xFFFFAB00))
                        }
                    }
                    if (row.status == "pending") {
                        IconButton(onClick = { scope.launch { repo.togglePin(row); onMessage(if (!row.pinned) "Pinned to next run" else "Unpinned"); onChanged() } }) {
                            Icon(Icons.Default.PushPin, if (row.pinned) "Unpin" else "Pin", tint = if (row.pinned) Color(0xFFFFAB00) else LocalContentColor.current)
                        }
                    }
                    IconButton(onClick = { pendingDelete = row }) {
                        Icon(Icons.Default.Delete, "Delete")
                    }
                }
            }
        }
    }
    playingVideo?.let { vRow ->
        AlertDialog(
            onDismissRequest = { playingVideo = null },
            title = { Text(vRow.title, fontWeight = FontWeight.Bold, maxLines = 1) },
            text = {
                AndroidView(
                    factory = { ctx ->
                        VideoView(ctx).apply {
                            val ctrl = MediaController(ctx)
                            ctrl.setAnchorView(this)
                            setMediaController(ctrl)
                            setVideoURI(Uri.parse(vRow.fileUrl))
                            setOnPreparedListener { mp -> mp.isLooping = false; start() }
                        }
                    },
                    modifier = Modifier.fillMaxWidth().height(240.dp)
                )
            },
            confirmButton = {
                TextButton(onClick = { playingVideo = null }) { Text("Close") }
            }
        )
    }
    pendingDelete?.let { target ->
        AlertDialog(
            onDismissRequest = { pendingDelete = null },
            title = { Text("Delete Permanently?", fontWeight = FontWeight.Bold) },
            text = { Text("Delete \"${target.title}\" from both Cloudflare R2 Storage and Firebase Queue?") },
            confirmButton = {
                Button(
                    colors = ButtonDefaults.buttonColors(containerColor = Color(0xFFEF4444), contentColor = Color.White),
                    onClick = {
                        val row = target
                        pendingDelete = null
                        scope.launch {
                            repo.deleteItem(row)
                            onMessage("Deleted from R2 & Firebase")
                            onChanged()
                        }
                    }
                ) { Text("Delete") }
            },
            dismissButton = {
                TextButton(onClick = { pendingDelete = null }) { Text("Cancel") }
            }
        )
    }
}

@Composable
fun DashboardMobileTab(repo: StockRepository, earnings: JSONObject, queueCount: Int) {
    val scope = rememberCoroutineScope()
    var schedEnabled by remember { mutableStateOf(true) }
    var schedTime by remember { mutableStateOf("10:00") }
    var countdownText by remember { mutableStateOf("--h --m --s") }
    LaunchedEffect(Unit) {
        runCatching {
            val (en, tm) = repo.fetchScheduleSettings()
            schedEnabled = en
            schedTime = tm
        }
        while (true) {
            val tz = java.util.TimeZone.getTimeZone("Asia/Dhaka")
            val nowCal = java.util.Calendar.getInstance(tz)
            val parts = schedTime.split(":")
            val th = parts.getOrNull(0)?.toIntOrNull() ?: 10
            val tm = parts.getOrNull(1)?.toIntOrNull() ?: 0
            val tgt = (nowCal.clone() as java.util.Calendar).apply {
                set(java.util.Calendar.HOUR_OF_DAY, th)
                set(java.util.Calendar.MINUTE, tm)
                set(java.util.Calendar.SECOND, 0)
                set(java.util.Calendar.MILLISECOND, 0)
                if (!after(nowCal)) add(java.util.Calendar.DAY_OF_MONTH, 1)
            }
            val diffSec = ((tgt.timeInMillis - nowCal.timeInMillis) / 1000L).coerceAtLeast(0L)
            countdownText = "%02dh %02dm %02ds".format(diffSec / 3600, (diffSec % 3600) / 60, diffSec % 60)
            kotlinx.coroutines.delay(1000L)
        }
    }
    val total = earnings.optJSONObject("summary")?.optDouble("totalAvailableBalance", 0.0) ?: 0.0
    val sites = listOf(
        "Adobe Stock" to (earnings.optJSONObject("adobe")?.optDouble("available", 0.0) ?: 0.0),
        "Shutterstock" to (earnings.optJSONObject("shutterstock")?.optDouble("unpaid", 0.0) ?: 0.0),
        "Pond5" to (earnings.optJSONObject("pond5")?.optDouble("balance", 0.0) ?: 0.0),
        "Freepik" to (earnings.optJSONObject("freepik")?.optDouble("balance", 0.0) ?: 0.0),
        "Vecteezy" to (earnings.optJSONObject("vecteezy")?.optDouble("balance", 0.0) ?: 0.0),
    )
    LazyColumn(contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item {
            Card(colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.primary), modifier = Modifier.fillMaxWidth()) {
                Column(Modifier.padding(18.dp)) {
                    Text("Total Available Balance", color = Color.White.copy(alpha = 0.85f))
                    Text("$${"%.2f".format(total)}", color = Color.White, style = MaterialTheme.typography.headlineLarge, fontWeight = FontWeight.ExtraBold)
                    Text("Queue items: $queueCount · Daily $schedTime BDT", color = Color.White.copy(alpha = 0.85f), style = MaterialTheme.typography.bodySmall)
                    Spacer(Modifier.height(8.dp))
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            if (schedEnabled) "⏳ Next Auto-Run: $countdownText" else "⏸ Schedule Paused · Manual Only",
                            color = Color.White,
                            fontWeight = FontWeight.Bold,
                            style = MaterialTheme.typography.bodyMedium
                        )
                        Switch(
                            checked = schedEnabled,
                            onCheckedChange = { v ->
                                schedEnabled = v
                                scope.launch { runCatching { repo.saveScheduleEnabled(v) } }
                            }
                        )
                    }
                }
            }
        }
        items(sites) { (name, amt) ->
            val accent = when (name) {
                "Adobe Stock" -> Color(0xFFFFAB00)
                "Shutterstock" -> Color(0xFFEF4444)
                "Pond5" -> Color(0xFFFF8A00)
                "Freepik" -> Color(0xFF0EA5E9)
                else -> Color(0xFFF59E0B)
            }
            Card(
                modifier = Modifier.fillMaxWidth(),
                colors = CardDefaults.cardColors(containerColor = accent.copy(alpha = 0.12f))
            ) {
                Row(Modifier.padding(16.dp).fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text(name, fontWeight = FontWeight.Bold)
                    Text("$${"%.2f".format(amt)}", fontWeight = FontWeight.ExtraBold, color = accent)
                }
            }
        }
    }
}

@Composable
fun ScheduleMobileTab(repo: StockRepository, queue: List<QueueRow>) {
    val scope = rememberCoroutineScope()
    var schedEnabled by remember { mutableStateOf(true) }
    var schedTime by remember { mutableStateOf("10:00") }
    LaunchedEffect(Unit) {
        runCatching {
            val (en, tm) = repo.fetchScheduleSettings()
            schedEnabled = en
            schedTime = tm
        }
    }
    val pending = queue.filter { it.status == "pending" }
    LazyColumn(contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        item {
            Card(Modifier.fillMaxWidth()) {
                Row(
                    Modifier.padding(14.dp).fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(
                            if (schedEnabled) "Auto-Schedule: ON ($schedTime BDT)" else "Auto-Schedule: OFF",
                            fontWeight = FontWeight.ExtraBold
                        )
                        Text(
                            if (schedEnabled) "Daily scheduled uploads active" else "Paused · Manual runs only",
                            style = MaterialTheme.typography.bodySmall
                        )
                    }
                    Switch(
                        checked = schedEnabled,
                        onCheckedChange = { v ->
                            schedEnabled = v
                            scope.launch { runCatching { repo.saveScheduleEnabled(v) } }
                        }
                    )
                }
            }
        }
        if (pending.isEmpty()) {
            item { Text("No pending files scheduled.") }
        } else {
            items(pending.withIndex().toList()) { (idx, row) ->
                val daySlot = (idx / 5) + 1
                Card(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(14.dp)) {
                        Text("Day Batch #$daySlot · ${row.title}", fontWeight = FontWeight.Bold)
                        Text("${row.contentType} · ${row.targets.joinToString()}", style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
        }
    }
}

@Composable
fun EarningsMobileTab(earnings: JSONObject) {
    val total = earnings.optJSONObject("summary")?.optDouble("totalAvailableBalance", 0.0) ?: 0.0
    val sites = listOf(
        "Adobe Stock" to (earnings.optJSONObject("adobe")?.optDouble("yearlyEarnings", 0.0) ?: 0.0),
        "Shutterstock" to (earnings.optJSONObject("shutterstock")?.optDouble("lifetimeTotal", 0.0) ?: 0.0),
        "Pond5" to (earnings.optJSONObject("pond5")?.optDouble("totalSales", 0.0) ?: 0.0),
        "Freepik" to (earnings.optJSONObject("freepik")?.optDouble("totalEarnings", 0.0) ?: 0.0),
        "Vecteezy" to (earnings.optJSONObject("vecteezy")?.optDouble("totalEarnings", 0.0) ?: 0.0),
    )
    val ctObj = earnings.optJSONObject("byContentType") ?: JSONObject()
    val cts = PlatformMatrix.contentTypes.map { ct -> ct.label to (ctObj.optJSONObject(ct.id)?.optDouble("amount", 0.0) ?: 0.0) }
    val siteSum = sites.sumOf { it.second }.coerceAtLeast(0.01)
    val ctSum = cts.sumOf { it.second }.coerceAtLeast(0.01)

    LazyColumn(contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item { Card(Modifier.fillMaxWidth()) { Column(Modifier.padding(16.dp)) { Text("Total Available Balance"); Text("$${"%.2f".format(total)}", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.ExtraBold) } } }
        item {
            Card(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Earnings by Platform", fontWeight = FontWeight.Bold)
                    sites.forEach { (name, amt) ->
                        val frac = (amt / siteSum).toFloat().coerceIn(0f, 1f)
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) { Text(name); Text("$${"%.2f".format(amt)}") }
                        LinearProgressIndicator(progress = { frac }, modifier = Modifier.fillMaxWidth())
                    }
                }
            }
        }
        item {
            Card(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Earnings by Content Type", fontWeight = FontWeight.Bold)
                    cts.forEach { (label, amt) ->
                        val frac = (amt / ctSum).toFloat().coerceIn(0f, 1f)
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) { Text(label); Text("$${"%.2f".format(amt)}") }
                        LinearProgressIndicator(progress = { frac }, modifier = Modifier.fillMaxWidth())
                    }
                }
            }
        }
        item {
            val recArr = earnings.optJSONArray("recentSales")
            Card(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    val psTot = earnings.optJSONObject("portfolioStatus")?.optJSONObject("totals")
                    Text("📂 Approved: ${psTot?.optInt("approved", 0) ?: 0} · Pending: ${psTot?.optInt("pending", 0) ?: 0} · Rejected: ${psTot?.optInt("rejected", 0) ?: 0}", fontWeight = FontWeight.Bold)
                    HorizontalDivider()
                    Text("🛒 Live Recent Sales (${recArr?.length() ?: 0})", fontWeight = FontWeight.Bold)
                    if (recArr == null || recArr.length() == 0) {
                        Text("Run Earnings Sync to load sold items.", style = MaterialTheme.typography.bodySmall)
                    } else {
                        for (i in 0 until minOf(recArr.length(), 20)) {
                            val r = recArr.optJSONObject(i) ?: continue
                            val title = r.optString("title", r.optString("itemId", "Sold Item"))
                            val plat = r.optString("platform", "")
                            val mt = r.optString("mediaType", "ASSET")
                            val dt = r.optString("date", "")
                            val amt = r.optDouble("amount", 0.0)
                            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                Column(Modifier.weight(1f)) {
                                    Text(title, fontWeight = FontWeight.SemiBold, maxLines = 1)
                                    Text("$plat · $mt · $dt", style = MaterialTheme.typography.bodySmall)
                                }
                                Text("$${"%.2f".format(amt)}", fontWeight = FontWeight.ExtraBold)
                            }
                            HorizontalDivider()
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun VpnMobileTab(repo: StockRepository) {
    val scope = rememberCoroutineScope()
    var mode by remember { mutableStateOf("none") }
    var name by remember { mutableStateOf("") }
    var config by remember { mutableStateOf("") }
    var user by remember { mutableStateOf("") }
    var pass by remember { mutableStateOf("") }
    var proxySrv by remember { mutableStateOf("") }
    var proxyUsr by remember { mutableStateOf("") }
    var proxyPwd by remember { mutableStateOf("") }
    var keepProxy by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf("") }
    LazyColumn(contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        item { Text("VPN Tunnel (OpenVPN / WireGuard)", fontWeight = FontWeight.ExtraBold) }
        item {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf("none" to "Off", "openvpn" to "OpenVPN", "wireguard" to "WireGuard").forEach { (id, lbl) ->
                    FilterChip(selected = mode == id, onClick = { mode = id }, label = { Text(lbl) })
                }
            }
        }
        item {
            OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("Profile Name") }, modifier = Modifier.fillMaxWidth())
            Spacer(Modifier.height(8.dp))
            OutlinedTextField(value = config, onValueChange = { config = it }, label = { Text("Paste .ovpn / .conf Config") }, minLines = 4, modifier = Modifier.fillMaxWidth())
            Spacer(Modifier.height(8.dp))
            OutlinedTextField(value = user, onValueChange = { user = it }, label = { Text("Username (optional)") }, modifier = Modifier.fillMaxWidth())
            Spacer(Modifier.height(8.dp))
            OutlinedTextField(value = pass, onValueChange = { pass = it }, label = { Text("Password (optional)") }, modifier = Modifier.fillMaxWidth())
            Spacer(Modifier.height(12.dp))
            Text("HTTP Proxy Settings", fontWeight = FontWeight.Bold)
            OutlinedTextField(value = proxySrv, onValueChange = { proxySrv = it }, label = { Text("Proxy Server (host:port)") }, modifier = Modifier.fillMaxWidth())
            Spacer(Modifier.height(6.dp))
            OutlinedTextField(value = proxyUsr, onValueChange = { proxyUsr = it }, label = { Text("Proxy Username (optional)") }, modifier = Modifier.fillMaxWidth())
            Spacer(Modifier.height(6.dp))
            OutlinedTextField(value = proxyPwd, onValueChange = { proxyPwd = it }, label = { Text("Proxy Password (optional)") }, modifier = Modifier.fillMaxWidth())
            Spacer(Modifier.height(6.dp))
            FilterChip(selected = keepProxy, onClick = { keepProxy = !keepProxy }, label = { Text("Keep Proxy active inside VPN") })
            Spacer(Modifier.height(10.dp))
            Button(onClick = { scope.launch { status = runCatching { repo.saveVpn(mode, name, config, user, pass, proxySrv, proxyUsr, proxyPwd, keepProxy); "VPN & Proxy saved to Firebase!" }.getOrElse { it.message ?: "Error" } } }, modifier = Modifier.fillMaxWidth()) { Text("Save VPN & Proxy to Firebase") }
            Spacer(Modifier.height(6.dp))
            OutlinedButton(onClick = { scope.launch { status = runCatching { repo.triggerGithubWorkflow("stock-automation.yml", mapOf("run_mode" to "vpn_test")); "VPN test triggered!" }.getOrElse { it.message ?: "Error" } } }, modifier = Modifier.fillMaxWidth()) { Text("Test VPN on Runner") }
            if (status.isNotBlank()) Text(status, color = MaterialTheme.colorScheme.primary, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
fun GitHubMobileTab(repo: StockRepository) {
    val scope = rememberCoroutineScope()
    var ghRepo by remember { mutableStateOf(repo.ghRepo) }
    var ghTok by remember { mutableStateOf(repo.ghToken) }
    var status by remember { mutableStateOf("") }
    val secretNames = remember { listOf("FIREBASE_URL", "FIREBASE_SECRET", "R2_WORKER_URL", "R2_AUTH_TOKEN", "TG_BOT_TOKEN", "TG_CHAT_ID", "ADOBE_EMAIL", "ADOBE_PASSWORD", "ADOBE_GMAIL_USER", "ADOBE_GMAIL_PASS", "SHUTTERSTOCK_USER", "SHUTTERSTOCK_PASSWORD", "POND5_USER", "POND5_PASSWORD", "FREEPIK_EMAIL", "FREEPIK_PASSWORD", "VECTEEZY_EMAIL", "VECTEEZY_PASSWORD", "VECTEEZY_GMAIL_USER", "VECTEEZY_GMAIL_PASS") }
    val secretValues = remember { mutableStateMapOf("FIREBASE_URL" to StudioFirebaseConfig.DATABASE_URL, "R2_WORKER_URL" to StudioFirebaseConfig.R2_WORKER_URL) }

    LazyColumn(contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        item { Text("GitHub Actions Control", fontWeight = FontWeight.ExtraBold) }
        item {
            OutlinedTextField(value = ghRepo, onValueChange = { ghRepo = it }, label = { Text("GitHub Repo (owner/repo)") }, modifier = Modifier.fillMaxWidth())
            Spacer(Modifier.height(8.dp))
            OutlinedTextField(value = ghTok, onValueChange = { ghTok = it }, label = { Text("GitHub PAT Token") }, modifier = Modifier.fillMaxWidth())
            Spacer(Modifier.height(8.dp))
            OutlinedButton(onClick = { repo.ghRepo = ghRepo.trim(); repo.ghToken = ghTok.trim(); status = "GitHub config saved!" }, modifier = Modifier.fillMaxWidth()) { Text("Save GitHub Config") }
        }
        item {
            Button(onClick = { scope.launch { status = runCatching { repo.triggerGithubWorkflow("stock-automation.yml", mapOf("max_files" to "5", "force_run" to "true")); "Upload automation triggered!" }.getOrElse { it.message ?: "Error" } } }, modifier = Modifier.fillMaxWidth()) { Text("Run Upload Automation (5 Files)") }
            Spacer(Modifier.height(6.dp))
            Button(onClick = { scope.launch { status = runCatching { repo.triggerGithubWorkflow("stock-earnings.yml"); "Earnings sync triggered!" }.getOrElse { it.message ?: "Error" } } }, modifier = Modifier.fillMaxWidth()) { Text("Sync Live Earnings Now") }
        }
        item { HorizontalDivider(); Spacer(Modifier.height(6.dp)); Text("Push Repository Secrets (SealedBox)", fontWeight = FontWeight.ExtraBold) }
        items(secretNames) { key ->
            OutlinedTextField(
                value = secretValues[key] ?: "",
                onValueChange = { secretValues[key] = it },
                label = { Text(key) },
                modifier = Modifier.fillMaxWidth()
            )
        }
        item {
            Button(
                onClick = {
                    scope.launch {
                        status = runCatching {
                            val count = repo.pushGithubSecrets(secretValues.toMap())
                            secretValues.clear()
                            "Encrypted & pushed $count secret(s) to GitHub!"
                        }.getOrElse { it.message ?: "Secret push failed" }
                    }
                },
                modifier = Modifier.fillMaxWidth()
            ) { Text("Encrypt & Push Filled Secrets to GitHub") }
            Spacer(Modifier.height(8.dp))
            var savedSecrets by remember { mutableStateOf<List<String>>(emptyList()) }
            var confirmDeleteSecret by remember { mutableStateOf<String?>(null) }
            OutlinedButton(
                onClick = {
                    scope.launch {
                        runCatching { repo.listGithubSecrets() }
                            .onSuccess { savedSecrets = it; status = "Loaded ${it.size} saved secret(s)" }
                            .onFailure { status = it.message ?: "Load failed" }
                    }
                },
                modifier = Modifier.fillMaxWidth()
            ) { Text("🔄 Load Saved Secrets (Delete from Panel)") }
            Spacer(Modifier.height(6.dp))
            var showSessDialog by remember { mutableStateOf(false) }
            var sessSite by remember { mutableStateOf("shutterstock") }
            var sessJson by remember { mutableStateOf("") }
            OutlinedButton(onClick = { showSessDialog = true }, modifier = Modifier.fillMaxWidth()) {
                Text("🔐 Import Session Cookies (Cookie-Editor JSON)")
            }
            if (showSessDialog) {
                AlertDialog(
                    onDismissRequest = { showSessDialog = false },
                    title = { Text("🔐 Import Own Session Cookies") },
                    text = {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                                listOf("shutterstock", "adobe", "freepik", "pond5").forEach { s ->
                                    FilterChip(selected = sessSite == s, onClick = { sessSite = s }, label = { Text(s.take(5).uppercase()) })
                                }
                            }
                            OutlinedTextField(
                                value = sessJson,
                                onValueChange = { sessJson = it },
                                label = { Text("Cookie-Editor JSON") },
                                minLines = 4,
                                maxLines = 6,
                                modifier = Modifier.fillMaxWidth()
                            )
                        }
                    },
                    confirmButton = {
                        Button(onClick = {
                            showSessDialog = false
                            scope.launch {
                                status = runCatching {
                                    val n = repo.saveImportedSession(sessSite, sessJson)
                                    sessJson = ""
                                    "✅ Imported $n cookies for ${sessSite.uppercase()}!"
                                }.getOrElse { it.message ?: "Import failed" }
                            }
                        }) { Text("Save") }
                    },
                    dismissButton = { TextButton(onClick = { showSessDialog = false }) { Text("Cancel") } }
                )
            }
            savedSecrets.forEach { secName ->
                Row(
                    Modifier.fillMaxWidth().padding(vertical = 4.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(secName, fontWeight = FontWeight.Bold)
                    IconButton(onClick = { confirmDeleteSecret = secName }) {
                        Icon(Icons.Default.Delete, contentDescription = "Delete $secName", tint = MaterialTheme.colorScheme.error)
                    }
                }
            }
            confirmDeleteSecret?.let { target ->
                AlertDialog(
                    onDismissRequest = { confirmDeleteSecret = null },
                    title = { Text("Delete $target?") },
                    text = { Text("Permanently delete GitHub Secret \"$target\" from your repository?") },
                    confirmButton = {
                        Button(onClick = {
                            confirmDeleteSecret = null
                            scope.launch {
                                runCatching { repo.deleteGithubSecret(target) }
                                    .onSuccess {
                                        savedSecrets = savedSecrets.filterNot { it == target }
                                        status = "🗑️ Deleted secret: $target"
                                    }
                                    .onFailure { status = it.message ?: "Delete failed" }
                            }
                        }) { Text("Delete") }
                    },
                    dismissButton = { TextButton(onClick = { confirmDeleteSecret = null }) { Text("Cancel") } }
                )
            }
            if (status.isNotBlank()) Text(status, color = MaterialTheme.colorScheme.primary, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
fun SettingsMobileTab(repo: StockRepository, onSaved: () -> Unit) {
    var fbUrl by remember { mutableStateOf(repo.firebaseUrl) }
    var fbSec by remember { mutableStateOf(repo.firebaseSecret) }
    var r2Url by remember { mutableStateOf(repo.r2Url) }
    var r2Tok by remember { mutableStateOf(repo.r2Token) }
    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        OutlinedTextField(value = fbUrl, onValueChange = { fbUrl = it }, label = { Text("Firebase RTDB URL") }, modifier = Modifier.fillMaxWidth())
        OutlinedTextField(value = fbSec, onValueChange = { fbSec = it }, label = { Text("Firebase Secret") }, modifier = Modifier.fillMaxWidth())
        OutlinedTextField(value = r2Url, onValueChange = { r2Url = it }, label = { Text("R2 Worker URL") }, modifier = Modifier.fillMaxWidth())
        OutlinedTextField(value = r2Tok, onValueChange = { r2Tok = it }, label = { Text("R2 X-Auth-Token") }, modifier = Modifier.fillMaxWidth())
        Button(onClick = { repo.firebaseUrl = fbUrl; repo.firebaseSecret = fbSec; repo.r2Url = r2Url; repo.r2Token = r2Tok; onSaved() }, modifier = Modifier.fillMaxWidth()) { Text("Save Settings") }
    }
}
