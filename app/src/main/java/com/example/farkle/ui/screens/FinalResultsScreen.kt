package com.example.farkle.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.farkle.model.PlayerState
import com.example.farkle.ui.theme.*

// ── Resultats finaux ──────────────────────────────────────────────────────────
@Composable
fun FinalResultsScreen(players: List<PlayerState>, onRestart: () -> Unit) {
    val sorted = players.sortedByDescending { it.totalScore }
    val winner = sorted.first()

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MedBg)
            .padding(16.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Spacer(Modifier.height(32.dp))
        Text("Partie terminee", fontSize = 28.sp, fontWeight = FontWeight.Bold, color = MedDark)
        Spacer(Modifier.height(16.dp))

        Card(
            modifier = Modifier.fillMaxWidth(),
            colors = CardDefaults.cardColors(MedDark),
            shape = RoundedCornerShape(6.dp)
        ) {
            Column(Modifier.padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text("Vainqueur", fontSize = 13.sp, color = MedTextMuted)
                Text(winner.name, fontSize = 28.sp, fontWeight = FontWeight.Bold, color = MedGold)
                Text("${winner.totalScore} points", fontSize = 18.sp, color = Color(0xFFD4C4A0))
            }
        }

        Spacer(Modifier.height(16.dp))
        Text("Classement final", fontWeight = FontWeight.SemiBold, color = MedDark)
        Spacer(Modifier.height(8.dp))

        LazyColumn(modifier = Modifier.weight(1f)) {
            itemsIndexed(sorted) { rank, player ->
                Card(
                    modifier = Modifier.fillMaxWidth().padding(vertical = 3.dp),
                    colors = CardDefaults.cardColors(if (rank == 0) Color(0xFFD6EAC8) else MedCard),
                    shape = RoundedCornerShape(4.dp)
                ) {
                    Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            "${rank + 1}.",
                            fontWeight = FontWeight.Bold,
                            color = MedTextMuted,
                            modifier = Modifier.width(28.dp)
                        )
                        Text(
                            player.name,
                            fontWeight = FontWeight.SemiBold,
                            color = MedDark,
                            modifier = Modifier.weight(1f)
                        )
                        Text("${player.totalScore} pts", fontWeight = FontWeight.Bold, color = MedDark)
                    }
                }
            }
        }

        Spacer(Modifier.height(16.dp))

        Button(
            onClick = onRestart,
            modifier = Modifier.fillMaxWidth().height(52.dp),
            colors = ButtonDefaults.buttonColors(MedDark),
            shape = RoundedCornerShape(4.dp)
        ) {
            Text(
                "Nouvelle partie",
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
                color = MedGold
            )
        }
    }
}
