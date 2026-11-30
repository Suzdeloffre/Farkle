package com.example.farkle

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import com.example.farkle.ui.screens.FarkleApp
import com.example.farkle.ui.theme.FarkleTheme

// ── Activite ──────────────────────────────────────────────────────────────────
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { FarkleTheme { FarkleApp() } }
    }
}