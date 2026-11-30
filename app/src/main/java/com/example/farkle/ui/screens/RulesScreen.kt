package com.example.farkle.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.farkle.model.TARGET_SCORE
import com.example.farkle.ui.theme.*

// ── Ecran regles complet ──────────────────────────────────────────────────────
@Composable
fun RulesScreen(onClose: () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MedBg)
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .background(MedDark)
                .padding(horizontal = 16.dp, vertical = 14.dp)
        ) {
            Text(
                "Regles du Farkle",
                fontWeight = FontWeight.Bold,
                fontSize = 20.sp,
                color = MedGold,
                modifier = Modifier.align(Alignment.CenterStart)
            )
            TextButton(
                onClick = onClose,
                modifier = Modifier.align(Alignment.CenterEnd)
            ) {
                Text("Fermer", color = Color(0xFFD4C4A0), fontWeight = FontWeight.SemiBold)
            }
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(16.dp)
        ) {
            RulesSection(
                title = "Objectif",
                body  = "Soyez le premier joueur a atteindre $TARGET_SCORE points. " +
                        "A votre tour, lancez 6 des, choisissez les des qui rapportent des points, " +
                        "puis decidez de relancer ou de securiser vos points."
            )
            RulesSection(
                title = "Deroulement d'un tour",
                body  = "1. Cliquez sur Lancer les des pour commencer votre tour.\n" +
                        "2. Selectionnez au moins un de qui rapporte des points.\n" +
                        "3. Choisissez ensuite :\n" +
                        "   - Banquer : encaisser vos points et passer la main.\n" +
                        "   - Garder et relancer : relancer les des non selectionnes.\n\n" +
                        "Les combinaisons sont calculees pour le lancer en cours uniquement, " +
                        "pas pour l'ensemble du tour."
            )
            RulesSection(
                title = "Tableau des scores",
                body  = "As (1) seul       ->   100 pts\n" +
                        "Cinq (5) seul     ->    50 pts\n\n" +
                        "Brelans (3 des identiques) :\n" +
                        "  Brelan de 1     -> 1 000 pts\n" +
                        "  Brelan de 2     ->   200 pts\n" +
                        "  Brelan de 3     ->   300 pts\n" +
                        "  Brelan de 4     ->   400 pts\n" +
                        "  Brelan de 5     ->   500 pts\n" +
                        "  Brelan de 6     ->   600 pts\n\n" +
                        "Chaque de supplementaire double la valeur :\n" +
                        "  Carre de 4  = 800 pts\n" +
                        "  Quinte de 4 = 1 600 pts, etc."
            )
            RulesSection(
                title = "Bust (echec)",
                body  = "Si apres un lancer aucun de ne marque, c'est un Bust.\n" +
                        "Vous perdez TOUS les points accumules ce tour et passez la main.\n\n" +
                        "Exemple : vous relancez 3 des et obtenez 2, 3, 4 -> Bust !"
            )
            RulesSection(
                title = "Relancer les 6 des",
                body  = "Si vous reussissez a mettre les 6 des de cote, l'application " +
                        "vous propose de relancer les 6 des frais tout en conservant les points accumules. " +
                        "Attention : si vous bustez sur ce nouveau lancer, " +
                        "vous perdez tout ce qui a ete accumule durant ce tour."
            )
            RulesSection(
                title = "Strategie",
                body  = "- Relancer avec peu de des augmente fortement le risque de Bust.\n" +
                        "- Avec 1 ou 2 des restants, la probabilite de Bust est tres elevee.\n" +
                        "- Les 1 et les 5 sont les seuls des qui marquent seuls.\n" +
                        "- Avec 3 des, tenter un brelan est risque mais peut valoir le coup."
            )
            RulesSection(
                title = "Fin de partie",
                body  = "Des qu'un joueur atteint ou depasse $TARGET_SCORE points en banquant, " +
                        "la partie se termine. Le classement final s'affiche."
            )

            Spacer(Modifier.height(24.dp))

            Button(
                onClick = onClose,
                modifier = Modifier.fillMaxWidth().height(52.dp),
                colors = ButtonDefaults.buttonColors(MedDark),
                shape = RoundedCornerShape(4.dp)
            ) { Text("Fermer les regles", fontSize = 16.sp, color = MedGold) }

            Spacer(Modifier.height(16.dp))
        }
    }
}

@Composable
fun RulesSection(title: String, body: String) {
    Card(
        modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp),
        colors = CardDefaults.cardColors(MedCard),
        shape = RoundedCornerShape(6.dp)
    ) {
        Column(Modifier.padding(14.dp)) {
            Text(title, fontWeight = FontWeight.Bold, fontSize = 15.sp, color = MedDark)
            Divider(modifier = Modifier.padding(vertical = 6.dp), color = Color(0xFFD4C4A0))
            Text(body, fontSize = 13.sp, color = MedMid, lineHeight = 20.sp)
        }
    }
}
