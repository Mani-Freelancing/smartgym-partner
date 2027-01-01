# Suppress R8 missing-class errors for optional ML Kit text recognition scripts
# that are not bundled (only Latin OCR is used for UPI payment proofs).
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
