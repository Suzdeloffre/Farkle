package com.example.farkle.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.farkle.model.PlayerState
import com.example.farkle.model.TARGET_SCORE
import com.example.farkle.ui.theme.*

// ── Tableau des scores ────────────────────────────────────────────────────────
@Composable
fun ScoreTableScreen(
    players: List<PlayerState>,
    roundNumber: Int,
    canReturn: Boolean,
    onReturn: () -> Unit,
    onNext: () -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MedBg)
            .padding(16.dp)
    ) {
        Text("Tableau des scores", fontSize = 24.sp, fontWeight = FontWeight.Bold, color = MedDark)
        Text("Apres le tour $roundNumber", fontSize = 13.sp, color = MedTextMuted)
        Spacer(Modifier.height(14.dp))

        Card(
            modifier = Modifier.fillMaxWidth(),
            colors = CardDefaults.cardColors(MedDark),
            shape = RoundedCornerShape(6.dp)
        ) {
            Row(Modifier.padding(12.dp)) {
                Text("Joueur", color = MedGold, fontWeight = FontWeight.Bold, modifier = Modifier.weight(2f))
                Text("Total",  color = MedGold, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f), textAlign = TextAlign.Center)
                Text("Tours",  color = MedGold, fontWeight = FontWeight.Bold, modifier = Modifier.weight(2f), textAlign = TextAlign.End)
            }
        }

        Spacer(Modifier.height(4.dp))

        val sorted = players.sortedByDescending { it.totalScore }

        LazyColumn(modifier = Modifier.weight(1f)) {
            items(sorted) { player ->
                val isLeading = player.totalScore == players.maxOf { it.totalScore }
                val lastRound = player.roundHistory.lastOrNull()
                val isBusted  = lastRound == 0 && player.roundHistory.isNotEmpty()

                Card(
                    modifier = Modifier.fillMaxWidth().padding(vertical = 3.dp),
                    colors = CardDefaults.cardColors(
                        containerColor = when {
                            player.totalScore >= TARGET_SCORE -> Color(0xFFD6EAC8)
                            isBusted  -> Color(0xFFEDD4D4)
                            isLeading -> Color(0xFFFAEFCC)
                            else      -> MedCard
                        }
                    ),
                    shape = RoundedCornerShape(4.dp)
                ) {
                    Row(Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(2f)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                if (isBusted) Text(
                                    "BUST  ",
                                    color = MedRed,
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 11.sp
                                )
                                Text(
                                    player.name,
                                    fontWeight = FontWeight.SemiBold,
                                    color = if (isBusted) MedRed else MedDark
                                )
                            }
                            if (!isBusted && isLeading)
                                Text(
                                    "En tete",
                                    fontSize = 10.sp,
                                    color = MedGold,
                                    fontWeight = FontWeight.SemiBold
                                )
                        }
                        Text(
                            "${player.totalScore}",
                            fontWeight = FontWeight.Bold,
                            fontSize = 18.sp,
                            color = MedDark,
                            modifier = Modifier.weight(1f),
                            textAlign = TextAlign.Center
                        )
                        Text(
                            player.roundHistory.takeLast(4)
                                .joinToString(" > ") { if (it == 0) "BUST" else "+$it" },
                            fontSize = 10.sp,
                            color = MedTextMuted,
                            modifier = Modifier.weight(2f),
                            textAlign = TextAlign.End
                        )
                    }
                    LinearProgressIndicator(
                        progress = { (player.totalScore.toFloat() / TARGET_SCORE).coerceIn(0f, 1f) },
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 12.dp)
                            .padding(bottom = 8.dp),
                        color = if (player.totalScore >= TARGET_SCORE) MedGreen else MedGold,
                        trackColor = Color(0xFFD4C4A0)
                    )
                }
            }
        }

        Spacer(Modifier.height(14.dp))

        if (canReturn) {
            OutlinedButton(
                onClick = onReturn,
                modifier = Modifier.fillMaxWidth().height(48.dp),
                colors = ButtonDefaults.outlinedButtonColors(contentColor = MedDark),
                border = androidx.compose.foundation.BorderStroke(1.dp, MedMid),
                shape = RoundedCornerShape(4.dp)
            ) { Text("Retourner a mon tour", fontSize = 15.sp) }
            Spacer(Modifier.height(8.dp))
        }

        Button(
            onClick = onNext,
            modifier = Modifier.fillMaxWidth().height(52.dp),
            colors = ButtonDefaults.buttonColors(MedDark),
            shape = RoundedCornerShape(4.dp)
        ) {
            Text(
                "Tour suivant",
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
                color = MedGold
            )
        }
    }
}
