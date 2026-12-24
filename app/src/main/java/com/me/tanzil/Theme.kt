package com.me.tanzil

import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.text.font.*

@OptIn(ExperimentalTextApi::class)
private fun cairo(weight: FontWeight) = Font(R.font.cairo, weight,
    variationSettings = FontVariation.Settings(FontVariation.weight(weight.weight)))

private val Cairo = FontFamily(cairo(FontWeight.Normal), cairo(FontWeight.Medium),
    cairo(FontWeight.SemiBold), cairo(FontWeight.Bold))

private val DarkColors = darkColorScheme(
    primary = Color(0xFF00D4B6), onPrimary = Color(0xFF0F1117),
    secondaryContainer = Color(0xFF123B38), onSecondaryContainer = Color(0xFFF3F4F6),
    background = Color(0xFF0F1117), onBackground = Color(0xFFF3F4F6),
    surface = Color(0xFF181B24), onSurface = Color(0xFFF3F4F6), onSurfaceVariant = Color(0xFF9CA3AF),
    surfaceContainerLow = Color(0xFF181B24), surfaceContainerHighest = Color(0xFF2A2F3D),
    outline = Color(0xFF2A2F3D), outlineVariant = Color(0xFF2A2F3D), error = Color(0xFFF87171))

private val LightColors = lightColorScheme(
    primary = Color(0xFF0EA5E9), onPrimary = Color(0xFF0B1220),
    secondaryContainer = Color(0xFFE0F2FE), onSecondaryContainer = Color(0xFF0F172A),
    background = Color(0xFFF8FAFC), onBackground = Color(0xFF0F172A),
    surface = Color.White, onSurface = Color(0xFF0F172A), onSurfaceVariant = Color(0xFF475569),
    surfaceContainerLow = Color.White, surfaceContainerHighest = Color(0xFFE2E8F0),
    outline = Color(0xFFE2E8F0), outlineVariant = Color(0xFFE2E8F0), error = Color(0xFFDC2626))

private fun typography(): Typography {
    val t = Typography()
    return t.copy(
        headlineMedium = t.headlineMedium.copy(fontFamily = Cairo, fontWeight = FontWeight.Bold),
        titleMedium = t.titleMedium.copy(fontFamily = Cairo, fontWeight = FontWeight.SemiBold),
        bodyLarge = t.bodyLarge.copy(fontFamily = Cairo),
        bodyMedium = t.bodyMedium.copy(fontFamily = Cairo),
        bodySmall = t.bodySmall.copy(fontFamily = Cairo),
        labelLarge = t.labelLarge.copy(fontFamily = Cairo, fontWeight = FontWeight.SemiBold))
}

@Composable
fun AppTheme(dark: Boolean, content: @Composable () -> Unit) =
    MaterialTheme(if (dark) DarkColors else LightColors, typography = typography(), content = content)
