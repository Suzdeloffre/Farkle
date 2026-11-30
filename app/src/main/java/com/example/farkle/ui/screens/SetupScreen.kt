package com.example.farkle.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.farkle.model.MAX_PLAYERS
import com.example.farkle.model.MIN_PLAYERS
import com.example.farkle.model.TARGET_SCORE
import com.example.farkle.ui.theme.*

// ── Ecran setup ───────────────────────────────────────────────────────────────
@Composable
fun SetupScreen(onStart: (List<String>) -> Unit) {
    var count by remember { mutableStateOf(2) }
    val names  = remember(count) { mutableStateListOf(*Array(count) { "Joueur ${it + 1}" }) }
    var showRulesScreen by remember { mutableStateOf(false) }

    if (showRulesScreen) {
        RulesScreen(onClose = { showRulesScreen = false })
        return
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MedBg)
            .padding(16.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        val setupScrollState = rememberScrollState()

        Column(
            modifier = Modifier
                .weight(1f)
                .verticalScroll(setupScrollState),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Spacer(Modifier.height(12.dp))

            Text(
                "Farkle",
                fontSize = 40.sp,
                fontWeight = FontWeight.Bold,
                color = MedDark,
                letterSpacing = 3.sp
            )

            Spacer(Modifier.height(16.dp))

            // ── Encart but du jeu ─────────────────────────────────────────────
            Card(
                modifier = Modifier.fillMaxWidth(),
                colors = CardDefaults.cardColors(MedDark),
                shape = RoundedCornerShape(6.dp)
            ) {
                Column(Modifier.padding(16.dp)) {
                    Text("But du jeu", fontWeight = FontWeight.Bold, fontSize = 15.sp, color = MedGold)
                    Spacer(Modifier.height(6.dp))
                    Text(
                        "Soyez le premier joueur a atteindre $TARGET_SCORE points en lancant 6 des. " +
                                "Choisissez les des qui rapportent des points, relancez les autres " +
                                "- mais attention au Bust !",
                        fontSize = 13.sp,
                        color = Color(0xFFD4C4A0)
                    )
                    Spacer(Modifier.height(12.dp))
                    OutlinedButton(
                        onClick = { showRulesScreen = true },
                        modifier = Modifier.fillMaxWidth(),
                        colors = ButtonDefaults.outlinedButtonColors(contentColor = MedGold),
                        border = androidx.compose.foundation.BorderStroke(1.dp, MedGold),
                        shape = RoundedCornerShape(4.dp)
                    ) {
                        Text("Lire les regles completes", fontWeight = FontWeight.SemiBold)
                    }
                }
            }

            Spacer(Modifier.height(12.dp))

            // ── Selecteur joueurs ─────────────────────────────────────────────
            Card(
                modifier = Modifier.fillMaxWidth(),
                colors = CardDefaults.cardColors(MedCard),
                shape = RoundedCornerShape(6.dp)
            ) {
                Column(Modifier.padding(16.dp)) {
                    val canDecrease = count > MIN_PLAYERS
                    val canIncrease = count < MAX_PLAYERS

                    Text("Nombre de joueurs", fontWeight = FontWeight.SemiBold, color = MedDark)
                    Spacer(Modifier.height(12.dp))

                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.Center,
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Button(
                            onClick = { if (canDecrease) count-- },
                            enabled = canDecrease,
                            colors = ButtonDefaults.buttonColors(
                                containerColor = MedMid,
                                disabledContainerColor = Color(0xFFBFAA8A)
                            ),
                            modifier = Modifier.size(40.dp),
                            contentPadding = PaddingValues(0.dp),
                            shape = RoundedCornerShape(4.dp)
                        ) { Text("-", fontSize = 22.sp, color = Color.White) }

                        Text(
                            "  $count  ",
                            fontSize = 26.sp,
                            fontWeight = FontWeight.Bold,
                            color = MedDark
                        )

                        Button(
                            onClick = { if (canIncrease) count++ },
                            enabled = canIncrease,
                            colors = ButtonDefaults.buttonColors(
                                containerColor = MedMid,
                                disabledContainerColor = Color(0xFFBFAA8A)
                            ),
                            modifier = Modifier.size(40.dp),
                            contentPadding = PaddingValues(0.dp),
                            shape = RoundedCornerShape(4.dp)
                        ) { Text("+", fontSize = 22.sp, color = Color.White) }
                    }

                    if (!canDecrease) {
                        Text(
                            "Minimum $MIN_PLAYERS joueurs requis",
                            fontSize = 11.sp, color = MedTextMuted,
                            modifier = Modifier.fillMaxWidth(),
                            textAlign = TextAlign.Center
                        )
                    }
                    if (!canIncrease) {
                        Text(
                            "Maximum $MAX_PLAYERS joueurs",
                            fontSize = 11.sp, color = MedTextMuted,
                            modifier = Modifier.fillMaxWidth(),
                            textAlign = TextAlign.Center
                        )
                    }
                }
            }

            Spacer(Modifier.height(12.dp))

            // ── Noms des joueurs (scroll a partir de 2) ───────────────────────
            val needsScroll = count >= 2
            Card(
                modifier = Modifier
                    .fillMaxWidth()
                    .then(if (needsScroll) Modifier.height(210.dp) else Modifier.wrapContentHeight()),
                colors = CardDefaults.cardColors(MedCard),
                shape = RoundedCornerShape(6.dp)
            ) {
                Column(
                    modifier = Modifier
                        .padding(16.dp)
                        .then(if (needsScroll) Modifier.verticalScroll(rememberScrollState()) else Modifier)
                ) {
                    Text("Noms des joueurs", fontWeight = FontWeight.SemiBold, color = MedDark)
                    if (needsScroll) {
                        Text(
                            "Faites defiler pour voir tous les joueurs",
                            fontSize = 11.sp, color = MedTextMuted
                        )
                    }
                    Spacer(Modifier.height(8.dp))
                    names.forEachIndexed { i, name ->
                        OutlinedTextField(
                            value = name,
                            onValueChange = { names[i] = it },
                            label = { Text("Joueur ${i + 1}", color = MedTextMuted) },
                            singleLine = true,
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedBorderColor   = MedMid,
                                unfocusedBorderColor = Color(0xFFBFAA8A),
                                focusedTextColor     = MedDark,
                                unfocusedTextColor   = MedDark,
                                cursorColor          = MedMid
                            ),
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 4.dp)
                        )
                    }
                }
            }

            Spacer(Modifier.height(12.dp))
        }

        Spacer(Modifier.height(8.dp))

        Button(
            onClick = { onStart(names.map { it.ifBlank { "Joueur ?" } }) },
            modifier = Modifier.fillMaxWidth().height(52.dp),
            colors = ButtonDefaults.buttonColors(MedDark),
            shape = RoundedCornerShape(4.dp)
        ) {
            Text(
                "Commencer la partie",
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
                color = MedGold
            )
        }

        Spacer(Modifier.height(8.dp))
    }
}
