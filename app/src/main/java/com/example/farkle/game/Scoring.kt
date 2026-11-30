package com.example.farkle.game

// ── Logique de score Farkle ───────────────────────────────────────────────────
fun scoreForDice(dice: List<Int>): Int {
    if (dice.isEmpty()) return 0
    val counts = IntArray(7)
    dice.forEach { counts[it]++ }
    var score = 0
    for (face in 1..6) {
        val c = counts[face]
        if (c >= 3) {
            val baseTriple = if (face == 1) 1000 else face * 100
            var faceScore = baseTriple
            repeat(c - 3) { faceScore *= 2 }
            score += faceScore
        } else {
            if (face == 1) score += c * 100
            if (face == 5) score += c * 50
        }
    }
    return score
}

fun hasScoringDie(dice: List<Int>): Boolean {
    val counts = IntArray(7)
    dice.forEach { counts[it]++ }
    for (face in 1..6) {
        if (counts[face] >= 3) return true
        if (face == 1 && counts[1] > 0) return true
        if (face == 5 && counts[5] > 0) return true
    }
    return false
}

fun scoringDiceIndices(dice: List<Int>): Set<Int> {
    val counts = IntArray(7)
    dice.forEach { counts[it]++ }
    val result = mutableSetOf<Int>()
    for (face in 1..6) {
        if (counts[face] >= 3) {
            var found = 0
            dice.forEachIndexed { i, v ->
                if (v == face && found < counts[face]) { result.add(i); found++ }
            }
        }
    }
    dice.forEachIndexed { i, v ->
        if ((v == 1 || v == 5) && i !in result) result.add(i)
    }
    return result
}

fun describeCurrentScore(dice: List<Int>): String {
    if (dice.isEmpty()) return ""
    val counts = IntArray(7)
    dice.forEach { counts[it]++ }
    val parts = mutableListOf<String>()
    for (face in 1..6) {
        val c = counts[face]
        if (c >= 3) {
            val baseTriple = if (face == 1) 1000 else face * 100
            var pts = baseTriple
            repeat(c - 3) { pts *= 2 }
            val label = when (c) {
                3    -> "Brelan de $face"
                4    -> "Carre de $face"
                5    -> "Quinte de $face"
                6    -> "Six $face"
                else -> ""
            }
            parts.add("$label = $pts pts")
        } else {
            if (face == 1 && c > 0) parts.add("${c}x As = ${c * 100} pts")
            if (face == 5 && c > 0) parts.add("${c}x Cinq = ${c * 50} pts")
        }
    }
    return if (parts.isEmpty()) "Aucun point" else parts.joinToString("  /  ")
}
