package com.example.farkle.ui.screens

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.farkle.R
import com.example.farkle.game.*
import com.example.farkle.model.Die
import com.example.farkle.model.NUM_DICE
import com.example.farkle.model.PlayerState
import com.example.farkle.model.TARGET_SCORE
import com.example.farkle.ui.theme.*

private enum class ScoreTableMode { MidTurn, EndTurn }

// ── Ecran de jeu ──────────────────────────────────────────────────────────────
@Composable
fun GameScreen(initialPlayers: List<PlayerState>, onGameEnd: (List<PlayerState>) -> Unit) {
    var players          by remember { mutableStateOf(initialPlayers) }
    var currentIdx       by remember { mutableStateOf(0) }
    var dice             by remember { mutableStateOf(List(NUM_DICE) { Die(1) }) }
    var keptDice         by remember { mutableStateOf(setOf<Int>()) }
    var lockedDice       by remember { mutableStateOf(setOf<Int>()) }
    var turnScore        by remember { mutableStateOf(0) }
    var hasRolled        by remember { mutableStateOf(false) }
    // null = jeu, MidTurn = tableau consulte pendant le tour, EndTurn = tour fini
    var scoreTableMode   by remember { mutableStateOf<ScoreTableMode?>(null) }
    var showBustDialog   by remember { mutableStateOf(false) }
    var showAllKeptBanner by remember { mutableStateOf(false) }
    var roundNumber      by remember { mutableStateOf(1) }
    var showQuitDialog   by remember { mutableStateOf(false) }
    var showRulesScreen  by remember { mutableStateOf(false) }

    val currentPlayer    = players[currentIdx]
    val activeIndices    = (0 until NUM_DICE).filter { it !in lockedDice }
    val activeValues     = activeIndices.map { dice[it].value }
    val scoringActiveIndices = scoringDiceIndices(activeValues)
    val scoringInRoll    = scoringActiveIndices.map { activeIndices[it] }.toSet()
    
    val availableValues  = (0 until NUM_DICE).filter { it !in keptDice && it !in lockedDice }.map { dice[it].value }
    val currentRollDesc  = if (hasRolled) describeCurrentScore(availableValues) else ""
    val selectedScore    = scoreForDice(keptDice.map { dice[it].value })
    val bankableScore    = turnScore + selectedScore
    val allDiceKept      = (lockedDice.size + keptDice.size) == NUM_DICE
    val canRerollAllAfterFirstRollNoScore =
        hasRolled &&
        turnScore == 0 &&
        keptDice.isEmpty() &&
        lockedDice.isEmpty() &&
        !hasScoringDie(dice.map { it.value })

    fun advancePlayer() {
        val nextIdx = (currentIdx + 1) % players.size
        if (nextIdx == 0) roundNumber++
        currentIdx = nextIdx
        dice = List(NUM_DICE) { Die(1) }
        keptDice = emptySet()
        lockedDice = emptySet()
        turnScore = 0
        hasRolled = false
        showAllKeptBanner = false
    }

    // ── Dialog quitter ────────────────────────────────────────────────────────
    if (showQuitDialog) {
        AlertDialog(
            onDismissRequest = { showQuitDialog = false },
            title  = { Text("Quitter la partie ?", color = MedDark) },
            text   = { Text("La partie en cours sera perdue.", color = MedDark) },
            containerColor = MedCard,
            confirmButton = {
                TextButton(onClick = { onGameEnd(players) }) {
                    Text("Quitter", color = MedRed, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(onClick = { showQuitDialog = false }) {
                    Text("Annuler", color = MedMid)
                }
            }
        )
    }

    // ── Dialog Bust ───────────────────────────────────────────────────────────
    if (showBustDialog) {
        AlertDialog(
            onDismissRequest = {},
            title  = { Text("Bust !", fontWeight = FontWeight.Bold, color = MedRed) },
            text   = { Text("Aucun de ne marque. Vous perdez les $turnScore points accumules ce tour.", color = MedDark) },
            containerColor = MedCard,
            confirmButton = {
                TextButton(onClick = {
                    showBustDialog = false
                    players = players.mapIndexed { i, p ->
                        if (i == currentIdx) p.copy(roundHistory = p.roundHistory + 0) else p
                    }
                    turnScore = 0
                    keptDice = emptySet()
                    lockedDice = emptySet()
                    hasRolled = false
                    showAllKeptBanner = false
                    scoreTableMode = ScoreTableMode.EndTurn
                }) { Text("Compris", color = MedMid, fontWeight = FontWeight.Bold) }
            }
        )
    }

    // ── Ecran regles ──────────────────────────────────────────────────────────
    if (showRulesScreen) {
        RulesScreen(onClose = { showRulesScreen = false })
        return
    }

    // ── Tableau des scores ────────────────────────────────────────────────────
    if (scoreTableMode != null) {
        val winner = players.firstOrNull { it.totalScore >= TARGET_SCORE }
        if (winner != null) { onGameEnd(players); return }
        ScoreTableScreen(
            players     = players,
            roundNumber = roundNumber,
            canReturn   = scoreTableMode == ScoreTableMode.MidTurn,
            onReturn    = { scoreTableMode = null },
            onNext      = { scoreTableMode = null; advancePlayer() }
        )
        return
    }

    // ── UI principale ─────────────────────────────────────────────────────────
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MedBg)
            .padding(horizontal = 14.dp, vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Spacer(Modifier.height(14.dp))

        // ── En-tete joueur ────────────────────────────────────────────────────
        Card(
            modifier = Modifier.fillMaxWidth(),
            colors = CardDefaults.cardColors(MedDark),
            shape = RoundedCornerShape(6.dp)
        ) {
            Column(Modifier.padding(14.dp)) {
                Text("Tour $roundNumber", fontSize = 12.sp, color = MedTextMuted)
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        currentPlayer.name,
                        fontSize = 22.sp,
                        fontWeight = FontWeight.Bold,
                        color = MedGold,
                        modifier = Modifier.weight(1f)
                    )
                    TextButton(onClick = { showRulesScreen = true }) {
                        Text("Regles", fontSize = 12.sp, color = Color(0xFFD4C4A0))
                    }
                    TextButton(onClick = { showQuitDialog = true }) {
                        Text("Quitter", fontSize = 12.sp, color = MedRed)
                    }
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Text(
                        "Total : ${currentPlayer.totalScore} / $TARGET_SCORE",
                        fontSize = 13.sp,
                        color = Color(0xFFD4C4A0)
                    )
                    if (turnScore > 0)
                        Text(
                            "+$turnScore ce tour",
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = MedGold
                        )
                }
            }
        }

        Spacer(Modifier.height(10.dp))

        // ── Banniere "tous les des gardes" ────────────────────────────────────
        if (showAllKeptBanner) {
            Card(
                modifier = Modifier.fillMaxWidth(),
                colors = CardDefaults.cardColors(MedGreen),
                shape = RoundedCornerShape(6.dp)
            ) {
                Text(
                    "Les 6 des sont mis de cote - vous pouvez relancer les 6 des !",
                    modifier = Modifier.padding(10.dp),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Color.White,
                    textAlign = TextAlign.Center
                )
            }
            Spacer(Modifier.height(8.dp))
        }

        // ── Grille de des ─────────────────────────────────────────────────────
        Text("Vos des", fontSize = 12.sp, color = MedTextMuted)
        Spacer(Modifier.height(6.dp))

        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            (0 until 2).forEach { row ->
                Row(
                    horizontalArrangement = Arrangement.Center,
                    modifier = Modifier.fillMaxWidth()
                ) {
                    (0 until 3).forEach { col ->
                        val idx      = row * 3 + col
                        val die      = dice[idx]
                        val isLocked = idx in lockedDice
                        val isKept   = idx in keptDice
                        val isScoring = hasRolled && idx in scoringInRoll && !isKept && !isLocked

                        val imgRes = when (die.value) {
                            1    -> R.drawable.dice_1
                            2    -> R.drawable.dice_2
                            3    -> R.drawable.dice_3
                            4    -> R.drawable.dice_4
                            5    -> R.drawable.dice_5
                            else -> R.drawable.dice_6
                        }

                        Box(
                            modifier = Modifier
                                .padding(5.dp)
                                .size(62.dp)
                                .clip(RoundedCornerShape(6.dp))
                                .background(
                                    when {
                                        isLocked   -> MedGreenLight
                                        isKept     -> MedGreenLight
                                        isScoring  -> Color(0xFFFFF0C0)
                                        !hasRolled -> Color(0xFFEDE0C8)
                                        else       -> Color(0xFFDDD0B8)
                                    }
                                )
                                .border(
                                    width = if (isKept || isLocked) 2.5.dp else 1.5.dp,
                                    color = when {
                                        isLocked  -> MedGreen
                                        isKept    -> MedGreen
                                        isScoring -> MedGoldLight
                                        else      -> Color(0xFFBFAA8A)
                                    },
                                    shape = RoundedCornerShape(6.dp)
                                )
                                .clickable(enabled = hasRolled && !allDiceKept && (isScoring || isKept) && !isLocked) {
                                    keptDice = if (idx in keptDice) keptDice - idx else keptDice + idx
                                },
                            contentAlignment = Alignment.Center
                        ) {
                            Image(
                                painter = painterResource(imgRes),
                                contentDescription = "De ${die.value}",
                                modifier = Modifier.size(44.dp)
                            )
                        }
                    }
                }
            }
        }

        // ── Legende ───────────────────────────────────────────────────────────
        if (hasRolled) {
            Spacer(Modifier.height(5.dp))
            Row(
                horizontalArrangement = Arrangement.spacedBy(14.dp),
                modifier = Modifier.fillMaxWidth()
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        Modifier.size(10.dp)
                            .background(Color(0xFFFFF0C0), RoundedCornerShape(2.dp))
                            .border(1.dp, MedGoldLight, RoundedCornerShape(2.dp))
                    )
                    Spacer(Modifier.width(4.dp))
                    Text("Peut scorer", fontSize = 11.sp, color = MedTextMuted)
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        Modifier.size(10.dp)
                            .background(MedGreenLight, RoundedCornerShape(2.dp))
                            .border(1.dp, MedGreen, RoundedCornerShape(2.dp))
                    )
                    Spacer(Modifier.width(4.dp))
                    Text("Garde", fontSize = 11.sp, color = MedTextMuted)
                }
            }
        }

        // ── Panneau combinaisons inline ───────────────────────────────────────
        if (hasRolled) {
            Spacer(Modifier.height(8.dp))
            Card(
                modifier = Modifier.fillMaxWidth(),
                colors = CardDefaults.cardColors(MedCard),
                shape = RoundedCornerShape(6.dp)
            ) {
                Column(Modifier.padding(horizontal = 12.dp, vertical = 10.dp)) {
                    Text(
                        "Combinaisons de ce lancer",
                        fontWeight = FontWeight.SemiBold,
                        fontSize = 13.sp,
                        color = MedDark
                    )
                    Spacer(Modifier.height(4.dp))
                    when {
                        allDiceKept -> Text(
                            "Tous les des sont de cote - relancez les 6 !",
                            fontSize = 13.sp,
                            color = MedGreen,
                            fontWeight = FontWeight.SemiBold
                        )
                        currentRollDesc == "Aucun point" -> Text(
                            "Aucune combinaison",
                            fontSize = 13.sp,
                            color = MedRed
                        )
                        else -> Text(currentRollDesc, fontSize = 13.sp, color = MedMid)
                    }

                    if (keptDice.isNotEmpty() && !allDiceKept) {
                        Spacer(Modifier.height(6.dp))
                        Divider(color = Color(0xFFD4C4A0))
                        Spacer(Modifier.height(6.dp))
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                "Selection : ${keptDice.map { dice[it].value }.sorted().joinToString(", ")}",
                                fontSize = 12.sp,
                                color = MedGreen
                            )
                            Text(
                                "+$selectedScore pts",
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Bold,
                                color = MedGreen
                            )
                        }
                    }

                    if (turnScore > 0) {
                        Spacer(Modifier.height(4.dp))
                        Text(
                            "Accumule ce tour : $turnScore pts",
                            fontSize = 12.sp,
                            color = MedGreen,
                            fontWeight = FontWeight.SemiBold
                        )
                    }
                }
            }
        }

        Spacer(Modifier.weight(1f))

        // ── Actions ───────────────────────────────────────────────────────────

        // Cas 1 : pas encore lance → "Lancer les des"
        if (!hasRolled) {
            Button(
                onClick = {
                    dice = List(NUM_DICE) { Die((1..6).random()) }
                    keptDice = emptySet()
                    lockedDice = emptySet()
                    hasRolled = true
                    showAllKeptBanner = false
                },
                modifier = Modifier.fillMaxWidth().height(52.dp),
                colors = ButtonDefaults.buttonColors(MedMid),
                shape = RoundedCornerShape(4.dp)
            ) {
                Text(
                    "Lancer les des",
                    fontSize = 16.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Color.White
                )
            }
        }
        // Cas 2 : premier lancer sans aucun point → relancer les 6 des
        else if (canRerollAllAfterFirstRollNoScore) {
            Button(
                onClick = {
                    dice = List(NUM_DICE) { Die((1..6).random()) }
                    keptDice = emptySet()
                    lockedDice = emptySet()
                    hasRolled = true
                    showAllKeptBanner = false
                },
                modifier = Modifier.fillMaxWidth().height(52.dp),
                colors = ButtonDefaults.buttonColors(MedMid),
                shape = RoundedCornerShape(4.dp)
            ) {
                Text(
                    "Aucun point - relancer les 6 des",
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Color.White
                )
            }
        }
        // Cas 3 : tous les 6 des gardes → relancer les 6 des frais
        else if (allDiceKept) {
            val gainedAll = scoreForDice(keptDice.map { dice[it].value })
            Button(
                onClick = {
                    turnScore += gainedAll
                    val newDice = List(NUM_DICE) { Die((1..6).random()) }
                    dice = newDice
                    keptDice = emptySet()
                    lockedDice = emptySet()
                    hasRolled = true
                    showAllKeptBanner = true

                    // Verifier bust sur les 6 nouveaux des
                    if (!hasScoringDie(newDice.map { it.value })) {
                        turnScore = 0
                        showBustDialog = true
                        showAllKeptBanner = false
                    }
                },
                modifier = Modifier.fillMaxWidth().height(52.dp),
                colors = ButtonDefaults.buttonColors(MedGreen),
                shape = RoundedCornerShape(4.dp)
            ) {
                Text(
                    "Relancer les 6 des  (+$gainedAll pts)",
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Color.White
                )
            }
        }
        // Cas 4 : lancer en cours, selection en attente
        else {
            Button(
                onClick = {
                    val keptValues = keptDice.map { dice[it].value }
                    val gained = scoreForDice(keptValues)
                    turnScore += gained

                    lockedDice = lockedDice + keptDice
                    keptDice = emptySet()

                    val newDice = List(NUM_DICE) { idx ->
                        if (idx in lockedDice) dice[idx]
                        else Die((1..6).random())
                    }
                    dice = newDice
                    hasRolled = true

                    val available = (0 until NUM_DICE).filter { it !in lockedDice }
                    if (!hasScoringDie(available.map { newDice[it].value })) {
                        turnScore = 0
                        showBustDialog = true
                    }
                },
                enabled = keptDice.isNotEmpty(),
                modifier = Modifier.fillMaxWidth().height(48.dp),
                colors = ButtonDefaults.buttonColors(
                    containerColor = MedMid,
                    disabledContainerColor = Color(0xFFBFAA8A)
                ),
                shape = RoundedCornerShape(4.dp)
            ) {
                Text("Garder et relancer", fontSize = 15.sp, color = Color.White)
            }
        }

        Spacer(Modifier.height(8.dp))

        // Bouton Banquer
        Button(
            onClick = {
                val finalTurnScore = bankableScore
                players = players.mapIndexed { i, p ->
                    if (i == currentIdx)
                        p.copy(
                            totalScore   = p.totalScore + finalTurnScore,
                            roundHistory = p.roundHistory + finalTurnScore
                        )
                    else p
                }
                turnScore = 0
                keptDice = emptySet()
                lockedDice = emptySet()
                hasRolled = false
                showAllKeptBanner = false
                scoreTableMode = ScoreTableMode.EndTurn
            },
            enabled = bankableScore > 0,
            modifier = Modifier.fillMaxWidth().height(52.dp),
            colors = ButtonDefaults.buttonColors(
                containerColor = MedGreen,
                disabledContainerColor = Color(0xFFBFAA8A)
            ),
            shape = RoundedCornerShape(4.dp)
        ) {
            Text(
                if (bankableScore > 0) "Banquer  (+$bankableScore pts)" else "Banquer",
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
                color = Color.White
            )
        }

        Spacer(Modifier.height(4.dp))

        TextButton(onClick = { scoreTableMode = ScoreTableMode.MidTurn }) {
            Text("Voir le tableau des scores", color = MedTextMuted, fontSize = 13.sp)
        }
    }
}
