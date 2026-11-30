package com.example.farkle.model

// ── Constantes ────────────────────────────────────────────────────────────────
const val TARGET_SCORE = 4000
const val NUM_DICE     = 6
const val MIN_PLAYERS  = 2
const val MAX_PLAYERS  = 10

// ── Modeles ───────────────────────────────────────────────────────────────────
data class Die(val value: Int)

data class PlayerState(
    val name: String,
    val totalScore: Int = 0,
    val roundHistory: List<Int> = emptyList()
)
