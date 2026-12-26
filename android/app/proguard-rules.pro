# ML Kit discovers these components by class name from manifest metadata.
-keep class com.google.mlkit.** implements com.google.firebase.components.ComponentRegistrar { *; }
-keep class com.google.mlkit.**Registrar { *; }
-keep class ai.onnxruntime.** { *; }
