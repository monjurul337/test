package com.stockcontentstudio.app

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

// Web CONTENT_TYPES colors (index.html) for the row labels.
private val MATRIX_TYPE_COLORS = mapOf(
    "VIDEO" to Color(0xFF10B981),
    "PHOTO" to Color(0xFF2563EB),
    "VECTOR" to Color(0xFF7C3AED),
    "PSD" to Color(0xFF0EA5E9),
    "MOTION" to Color(0xFF8B5CF6),
    "AUDIO" to Color(0xFFF59E0B),
    "AI" to Color(0xFFEC4899),
)

private val MATRIX_LABEL_W = 132.dp
private val MATRIX_CELL_W = 96.dp

/**
 * Platform Content Support Matrix — port of web renderMatrix, with live state:
 * "✅ Supported" / "🔒 Locked" (lockedSites) / "⏸ Paused" (format rules) /
 * "HAR" (HAR pending) / "— Locked / No" (type not supported on that platform).
 * The AI row mirrors web: AI Generated Flag (ON) is allowed on adobe, freepik, vecteezy only.
 */
@Composable
fun MatrixTab(
    palette: HubPalette,
    lockedSites: Set<String>,
    formatRules: Map<String, Boolean>
) {
    val platforms = AppCatalog.platforms
    val rows = AppCatalog.contentTypes.map { ct -> Triple(ct.id, ct.label, ct.supported) } +
        Triple("AI", "AI Generated Flag (ON)", setOf("adobe", "freepik", "vecteezy"))
    val hScroll = rememberScrollState()

    LazyColumn(
        contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 4.dp, bottom = 100.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            HubCard(palette = palette) {
                HubSectionHeader("🧩 Platform Content Support Matrix", badge = "UI + Backend Guard", palette = palette)
                Text(
                    "Which content type each marketplace accepts — live locks, pauses and HAR status included.",
                    color = palette.muted,
                    fontSize = 12.sp
                )
            }
        }
        item {
            HubCard(palette = palette) {
                Column(modifier = Modifier.horizontalScroll(hScroll)) {
                    // Header row
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            "Content Type",
                            color = palette.muted,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.ExtraBold,
                            modifier = Modifier.width(MATRIX_LABEL_W).padding(end = 6.dp)
                        )
                        platforms.forEach { p ->
                            Row(
                                modifier = Modifier.width(MATRIX_CELL_W).padding(horizontal = 2.dp),
                                horizontalArrangement = Arrangement.Center,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    Modifier.size(8.dp).clip(CircleShape).background(p.color)
                                )
                                Spacer(Modifier.width(4.dp))
                                Text(p.shortCode, color = palette.text, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold)
                            }
                        }
                    }
                    Spacer(Modifier.height(8.dp))
                    rows.forEach { (ctId, label, allowed) ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 5.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(
                                modifier = Modifier.width(MATRIX_LABEL_W).padding(end = 6.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    Modifier.size(8.dp).clip(CircleShape)
                                        .background(MATRIX_TYPE_COLORS[ctId] ?: palette.gold)
                                )
                                Spacer(Modifier.width(6.dp))
                                Text(label, color = palette.text, fontSize = 11.5.sp, fontWeight = FontWeight.Bold, maxLines = 2)
                            }
                            platforms.forEach { p ->
                                val (cellText, cellColor) = when {
                                    p.id !in allowed -> "— Locked / No" to palette.muted
                                    p.id in lockedSites -> "🔒 Locked" to palette.red
                                    AppCatalog.isFormatPaused(p.id, ctId, formatRules) -> "⏸ Paused" to palette.gold
                                    p.harPending -> "HAR" to palette.gold
                                    else -> "✅ Supported" to palette.green
                                }
                                Box(
                                    modifier = Modifier
                                        .width(MATRIX_CELL_W)
                                        .padding(horizontal = 2.dp)
                                        .clip(RoundedCornerShape(8.dp))
                                        .background(cellColor.copy(alpha = 0.12f))
                                        .border(1.dp, cellColor.copy(alpha = 0.3f), RoundedCornerShape(8.dp))
                                        .padding(horizontal = 4.dp, vertical = 7.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(cellText, color = cellColor, fontSize = 10.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center, maxLines = 1)
                                }
                            }
                        }
                    }
                }
            }
        }
        item {
            HubCard(palette = palette) {
                Text("Legend", color = palette.text, fontWeight = FontWeight.ExtraBold, fontSize = 13.sp)
                Spacer(Modifier.height(6.dp))
                Text("✅ Supported — this type can be submitted here", color = palette.muted, fontSize = 11.5.sp)
                Text("🔒 Locked — account locked in Control tab", color = palette.muted, fontSize = 11.5.sp)
                Text("⏸ Paused — format toggle is OFF in Control tab", color = palette.muted, fontSize = 11.5.sp)
                Text("HAR — paused, HAR capture pending", color = palette.muted, fontSize = 11.5.sp)
                Text("— Locked / No — marketplace does not accept this type", color = palette.muted, fontSize = 11.5.sp)
                Spacer(Modifier.height(4.dp))
                Text("AI Generated Flag (ON): only Adobe, Freepik and Vecteezy accept AI content.", color = palette.muted, fontSize = 11.5.sp)
            }
        }
    }
}
