package com.example.farkle.ui.screens

import androidx.compose.runtime.*
import com.example.farkle.model.PlayerState

private enum class AppScreen { Setup, Game, Results }

// ── Navigation ────────────────────────────────────────────────────────────────
@Composable
fun FarkleApp() {
    var screen  by remember { mutableStateOf(AppScreen.Setup) }
    var players by remember { mutableStateOf(listOf<PlayerState>()) }

    when (screen) {
        AppScreen.Setup   -> SetupScreen(onStart = { names ->
            players = names.map { PlayerState(it) }
            screen  = AppScreen.Game
        })
        AppScreen.Game    -> GameScreen(
            initialPlayers = players,
            onGameEnd = { final -> players = final; screen = AppScreen.Results }
        )
        AppScreen.Results -> FinalResultsScreen(players = players, onRestart = { screen = AppScreen.Setup })
    }
}
