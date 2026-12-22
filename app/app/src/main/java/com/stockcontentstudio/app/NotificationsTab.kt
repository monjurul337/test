package com.stockcontentstudio.app

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.NotificationsOff
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import org.json.JSONObject

private data class NtfItem(val id: String, val kind: String, val title: String, val body: String, val tab: String)

private fun ntfKey(id: String) = id.replace(Regex("[.#$\\[\\]/]"), "_")

@Composable
fun NotificationsTab(
    palette: HubPalette,
    settings: AppSettings,
    queueItems: List<QueueItem>,
    ghRuns: List<GhRun>,
    onOpenTab: (String) -> Unit,
    onNotify: (String) -> Unit
) {
    var filter by remember { mutableStateOf("all") }
    var fbRead by remember { mutableStateOf<Set<String>>(emptySet()) }
    var fbCleared by remember { mutableStateOf<Set<String>>(emptySet()) }
    val scope = rememberCoroutineScope()

    LaunchedEffect(Unit) {
        try {
            val raw = ApiClient.fbGet(settings, "dashboardSettings/notifications")
            if (raw != null) {
                val obj = JSONObject(raw)
                fun keys(name: String): Set<String> {
                    val o = obj.optJSONObject(name) ?: return emptySet()
                    val out = mutableSetOf<String>()
                    o.keys().forEach { out.add(it) }
                    return out
                }
                fbRead = keys("read")
                fbCleared = keys("cleared")
            }
        } catch (_: Exception) {
        }
    }

    val all = remember(queueItems, ghRuns) {
        val out = mutableListOf<NtfItem>()
        queueItems.forEach { it ->
            val st = it.status.lowercase()
            val err = it.siteErrors.values.firstOrNull { e -> e.isNotBlank() } ?: ""
            val fp = (st + "|" + err + "|" + it.retryCount).hashCode().toUInt().toString(36)
            val failedSites = it.siteStatuses.filterValues { v -> v.lowercase() == "failed" }.keys
            val isMeta = Regex("metadata|meta\\b").containsMatchIn(st + " " + err)
            if (isMeta && (st.contains("fail") || err.isNotBlank())) {
                out.add(NtfItem("meta-" + it.id + "-" + fp, "warning", "Metadata failed",
                    it.fileName + if (err.isNotBlank()) " — $err" else "", "queue"))
            } else if (st.contains("fail") || failedSites.isNotEmpty()) {
                out.add(NtfItem("file-" + it.id + "-" + fp, "error", "File failed",
                    it.fileName +
                        (if (failedSites.isNotEmpty()) " — failed on " + failedSites.joinToString(", ") else "") +
                        (if (err.isNotBlank()) " · $err" else ""), "queue"))
            }
        }
        ghRuns.forEach { r ->
            val st = r.conclusion.lowercase()
            if (st == "failure" || st == "timed_out" || st == "startup_failure") {
                out.add(NtfItem("run-" + r.id, "error", "Run failed", r.name + " — " + st, "control"))
            }
        }
        out
    }
    val visible = all.filter { ntfKey(it.id) !in fbCleared && (filter == "all" || it.kind == filter) }

    fun saveFb(read: Set<String>, cleared: Set<String>) {
        scope.launch {
            fun body(set: Set<String>): String {
                val o = JSONObject()
                set.forEach { o.put(it, true) }
                return o.toString()
            }
            val ok1 = ApiClient.fbPatch(settings, "dashboardSettings/notifications/read", body(read))
            val ok2 = ApiClient.fbPatch(settings, "dashboardSettings/notifications/cleared", body(cleared))
            onNotify(if (ok1 && ok2) "Notifications cleared in Firebase ✓" else "Firebase clear failed — check connection")
        }
    }

    LazyColumn(
        modifier = Modifier.fillMaxSize().padding(horizontal = 14.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        contentPadding = PaddingValues(vertical = 14.dp)
    ) {
        item {
            Column(
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp))
                    .background(palette.card).border(1.dp, palette.border, RoundedCornerShape(22.dp))
                    .padding(18.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Box(
                        Modifier.size(48.dp).clip(RoundedCornerShape(14.dp)).background(Color(0xFF7C3AED)),
                        contentAlignment = Alignment.Center
                    ) { Icon(Icons.Filled.Notifications, contentDescription = null, tint = Color.White) }
                    Column {
                        Text("Notifications", color = palette.text, fontSize = 22.sp, fontWeight = FontWeight.Bold)
                        Text(
                            "Live feed of failed files, metadata and runs from this panel. Stored on this device.",
                            color = palette.muted, fontSize = 12.sp
                        )
                    }
                }
                Spacer(Modifier.height(14.dp))
                Row(
                    Modifier.horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    listOf(
                        "all" to "All", "success" to "Success", "error" to "Errors",
                        "warning" to "Warnings", "info" to "Info"
                    ).forEach { (id, label) ->
                        val on = filter == id
                        Box(
                            Modifier.clip(RoundedCornerShape(10.dp))
                                .background(if (on) Color(0xFF7C3AED) else palette.cardAlt)
                                .clickable { filter = id }
                                .padding(horizontal = 13.dp, vertical = 8.dp)
                        ) {
                            Text(label, color = if (on) Color.White else palette.muted,
                                fontSize = 13.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                    Box(
                        Modifier.clip(RoundedCornerShape(10.dp)).background(palette.cardAlt)
                            .clickable {
                                val ids = all.map { ntfKey(it.id) }.toSet()
                                fbRead = fbRead + ids
                                saveFb(fbRead, fbCleared)
                            }
                            .padding(horizontal = 13.dp, vertical = 8.dp)
                    ) { Text("✓ Mark all read", color = palette.text, fontSize = 13.sp, fontWeight = FontWeight.Bold) }
                    Box(
                        Modifier.clip(RoundedCornerShape(10.dp)).background(palette.cardAlt)
                            .clickable {
                                val ids = all.map { ntfKey(it.id) }.toSet()
                                fbCleared = fbCleared + ids
                                fbRead = fbRead + ids
                                saveFb(fbRead, fbCleared)
                            }
                            .padding(horizontal = 13.dp, vertical = 8.dp)
                    ) { Text("🧹 Clear", color = palette.text, fontSize = 13.sp, fontWeight = FontWeight.Bold) }
                }
            }
        }
        if (visible.isEmpty()) {
            item {
                Column(
                    modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                        .background(palette.card).border(1.dp, palette.border, RoundedCornerShape(16.dp))
                        .padding(vertical = 44.dp, horizontal = 20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Icon(Icons.Filled.NotificationsOff, contentDescription = null, tint = palette.muted)
                    Spacer(Modifier.height(12.dp))
                    Text(
                        "No notifications yet. Failed files, metadata and runs will show up here.",
                        color = palette.muted, fontSize = 13.sp
                    )
                }
            }
        }
        items(visible) { n ->
            val isRead = ntfKey(n.id) in fbRead
            Row(
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(palette.card).border(1.dp, palette.border, RoundedCornerShape(16.dp))
                    .clickable {
                        fbRead = fbRead + ntfKey(n.id)
                        saveFb(fbRead, fbCleared)
                        onOpenTab(n.tab)
                    }
                    .padding(16.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Box(
                    Modifier.size(40.dp).clip(RoundedCornerShape(12.dp))
                        .background(if (n.kind == "warning") Color(0x29F59E0B) else Color(0x29F0433A)),
                    contentAlignment = Alignment.Center
                ) { Text(if (n.kind == "warning") "⚠️" else "❌", fontSize = 17.sp) }
                Column(Modifier.weight(1f)) {
                    Text(n.title, color = palette.text, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                    Text(n.body, color = palette.muted, fontSize = 13.sp)
                }
                if (!isRead) Box(Modifier.size(9.dp).clip(CircleShape).background(Color(0xFF9333EA)))
            }
        }
    }
}
