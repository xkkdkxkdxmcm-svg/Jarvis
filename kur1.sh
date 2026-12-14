set -e
mkdir -p app/src/main/java/com/ajan app/src/main/res/xml app/src/main/assets

cat > settings.gradle <<'EOF'
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositories { google(); mavenCentral() } }
include ':app'
EOF

cat > build.gradle <<'EOF'
plugins {
  id 'com.android.application' version '8.5.2' apply false
  id 'org.jetbrains.kotlin.android' version '1.9.24' apply false
}
EOF

cat > gradle.properties <<'EOF'
org.gradle.jvmargs=-Xmx2g
EOF

cat > app/build.gradle <<'EOF'
plugins {
  id 'com.android.application'
  id 'org.jetbrains.kotlin.android'
}
android {
  namespace 'com.ajan'
  compileSdk 34
  defaultConfig {
    applicationId 'com.ajan'
    minSdk 26
    targetSdk 34
    versionCode 1
    versionName '1.0'
  }
  compileOptions {
    sourceCompatibility JavaVersion.VERSION_17
    targetCompatibility JavaVersion.VERSION_17
  }
  kotlinOptions { jvmTarget = '17' }
}
EOF

cat > app/src/main/AndroidManifest.xml <<'EOF'
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <uses-permission android:name="android.permission.INTERNET"/>
  <queries>
    <intent>
      <action android:name="android.intent.action.MAIN"/>
      <category android:name="android.intent.category.LAUNCHER"/>
    </intent>
  </queries>
  <application android:label="Jarvis" android:allowBackup="false"
      android:theme="@android:style/Theme.DeviceDefault.NoActionBar">
    <activity android:name=".MainActivity" android:exported="true">
      <intent-filter>
        <action android:name="android.intent.action.MAIN"/>
        <category android:name="android.intent.category.LAUNCHER"/>
      </intent-filter>
    </activity>
    <service android:name=".AgentService" android:exported="false"
        android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">
      <intent-filter>
        <action android:name="android.accessibilityservice.AccessibilityService"/>
      </intent-filter>
      <meta-data android:name="android.accessibilityservice" android:resource="@xml/acc"/>
    </service>
  </application>
</manifest>
EOF

cat > app/src/main/res/xml/acc.xml <<'EOF'
<accessibility-service xmlns:android="http://schemas.android.com/apk/res/android"
    android:accessibilityEventTypes="typeWindowStateChanged"
    android:accessibilityFeedbackType="feedbackGeneric"
    android:accessibilityFlags="flagReportViewIds|flagIncludeNotImportantViews"
    android:canRetrieveWindowContent="true"
    android:canPerformGestures="true"/>
EOF

cat > app/src/main/assets/index.html <<'EOF'
<!DOCTYPE html>
<html lang="tr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
*{box-sizing:border-box}
body{margin:0;padding:16px;background:#0f172a;color:#e2e8f0;font-family:sans-serif}
input,textarea,button{width:100%;margin:6px 0;padding:14px;border-radius:12px;border:1px solid #334155;background:#1e293b;color:#fff;font-size:16px}
button{background:#2563eb;border:0;font-weight:bold}
.red{background:#dc2626}
label input{width:auto}
pre{white-space:pre-wrap;background:#020617;padding:12px;border-radius:12px;min-height:120px;font-size:13px}
</style></head><body>
<h2>🤖 Jarvis</h2>
<div id="st"></div>
<button onclick="Android.openAccess()">Ekran iznini aç (Erişilebilirlik)</button>
<input id="key" type="password" placeholder="OpenRouter API anahtarı">
<input id="model" placeholder="Model adı">
<input id="url" placeholder="API adresi">
<textarea id="task" rows="4" placeholder="Ne yapmamı istersin?"></textarea>
<label><input id="ask" type="checkbox" checked> Silme/gönderme öncesi bana sor</label>
<button onclick="go()">▶ Başlat</button>
<button class="red" onclick="Android.stop()">⏹ Durdur</button>
<pre id="log"></pre>
<script>
const $=id=>document.getElementById(id);
const c=JSON.parse(Android.load());
$('url').value=c.url||'https://openrouter.ai/api/v1/chat/completions';
$('model').value=c.model||'openrouter/auto';
$('key').value=c.key||'';
$('task').value=c.task||'';
function go(){
  const v={url:$('url').value.trim(),key:$('key').value.trim(),model:$('model').value.trim(),task:$('task').value.trim(),ask:$('ask').checked};
  if(!v.key||!v.task){alert('API anahtarı ve görev gerekli');return}
  const e=Android.start(JSON.stringify(v));
  if(e)alert(e);
}
setInterval(()=>{
  $('st').textContent=Android.ready()?'✅ Ekran izni açık':'❌ Ekran izni kapalı';
  $('log').textContent=Android.logs();
},1000);
</script></body></html>
EOF

cat > app/src/main/java/com/ajan/MainActivity.kt <<'EOF'
package com.ajan

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebView
import org.json.JSONObject

class MainActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val web = WebView(this)
        web.settings.javaScriptEnabled = true
        web.webChromeClient = WebChromeClient()
        web.addJavascriptInterface(Bridge(), "Android")
        web.loadUrl("file:///android_asset/index.html")
        setContentView(web)
    }

    inner class Bridge {
        private val prefs get() = getSharedPreferences("cfg", Context.MODE_PRIVATE)

        @JavascriptInterface
        fun load(): String = prefs.getString("cfg", "{}") ?: "{}"

        @JavascriptInterface
        fun start(json: String): String {
            prefs.edit().putString("cfg", json).apply()
            val s = AgentService.instance ?: return "Önce ekran iznini aç."
            val o = JSONObject(json)
            s.startTask(o.getString("url"), o.getString("key"), o.getString("model"),
                o.getString("task"), o.getBoolean("ask"))
            return ""
        }

        @JavascriptInterface
        fun stop() { AgentService.instance?.stopTask() }

        @JavascriptInterface
        fun openAccess() { startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)) }

        @JavascriptInterface
        fun ready(): Boolean = AgentService.instance != null

        @JavascriptInterface
        fun logs(): String = AgentService.logText()
    }
}
EOF
#SON1
