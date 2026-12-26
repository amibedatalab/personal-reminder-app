package app.roomi.roomi

import android.app.*
import android.content.*
import android.os.*
import android.speech.tts.*
import android.media.AudioManager
import org.json.JSONObject
import java.util.Calendar

class Reminders(val context: Context) {
    val prefs = context.getSharedPreferences("reminders", Context.MODE_PRIVATE)
    val alarm = context.getSystemService(AlarmManager::class.java)
    val notifications = context.getSystemService(NotificationManager::class.java)
    fun rows() = prefs.all.values.map { JSONObject(it as String) }.sortedBy { it.getLong("time") }
    fun pending(id: Int) = PendingIntent.getBroadcast(context, id,
        Intent(context, ReminderReceiver::class.java).putExtra("id", id),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    fun schedule(row: JSONObject) {
        val id = row.getInt("id")
        alarm.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, row.getLong("time"), pending(id))
        prefs.edit().putString(id.toString(), row.toString()).apply()
    }
    fun remove(id: Int) {
        alarm.cancel(pending(id))
        prefs.edit().remove(id.toString()).apply()
        notifications.cancel(id)
    }
    fun restore() {
        if (Build.VERSION.SDK_INT < 31 || alarm.canScheduleExactAlarms()) rows().forEach { schedule(it) }
    }
    fun deliver(id: Int) {
        val row = JSONObject(prefs.getString(id.toString(), null) ?: return)
        val repeat = row.getInt("repeat")
        if (repeat == 0) remove(id) else {
            val next = Calendar.getInstance()
            next.timeInMillis = row.getLong("time")
            do { next.add(Calendar.DAY_OF_MONTH, 1) }
            while (next.timeInMillis <= System.currentTimeMillis() ||
                (repeat == 2 && next.get(Calendar.DAY_OF_WEEK) in listOf(1,7)))
            schedule(row.put("time",next.timeInMillis))
        }
        val task = row.getString("title").take(3500)
        val channel = "tasks"
        if (Build.VERSION.SDK_INT >= 26) notifications.createNotificationChannel(
            NotificationChannel(channel,"Reminders",NotificationManager.IMPORTANCE_HIGH))
        val open = PendingIntent.getActivity(context,0,Intent(context,MainActivity::class.java),PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context,channel) else Notification.Builder(context)
        val note = builder.setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle(if(row.optString("language")=="hi-IN") "एक छोटी सी याद" else "A gentle reminder").setContentText(task)
            .setStyle(Notification.BigTextStyle().bigText(task))
            .setContentIntent(open).setAutoCancel(true).build()
        if (!notifications.areNotificationsEnabled()) return
        notifications.notify(id,note)
        val sound = context.getSystemService(AudioManager::class.java)
        if (row.getBoolean("speak") && sound.ringerMode == AudioManager.RINGER_MODE_NORMAL &&
            notifications.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL &&
            (Build.VERSION.SDK_INT < 26 || notifications.getNotificationChannel(channel).importance >= NotificationManager.IMPORTANCE_DEFAULT)) {
            val intent = Intent(context,VoiceService::class.java).putExtra("task",task).putExtra("language",row.optString("language","en-IN"))
            try {
                if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
            } catch (_: IllegalStateException) { /* Notification already delivered. */ }
        }
    }
}

class ReminderReceiver: BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val reminders = Reminders(context)
        val id=intent.getIntExtra("id",0)
        if(id>0){reminders.deliver(id);return}
        val pending=goAsync()
        Thread {
            try{
                if(id==0){
                    CalendarSync.register(context)
                    reminders.restore()
                }
                CalendarSync.update(context,delivery=id.takeIf{it<0})
            }catch(_:Exception){ /* Never deliver an unverified calendar alarm. */ }
            finally{pending.finish()}
        }.start()
    }
}

class VoiceService: Service() {
    private var engine: TextToSpeech? = null
    private val queue = mutableListOf<Triple<Int,String,String>>()
    private var ready = false
    private val handler = Handler(Looper.getMainLooper())
    override fun onBind(intent: Intent?) = null
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val channel = "reading"
        if (Build.VERSION.SDK_INT >= 26) getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel(channel,"Voice playback",NotificationManager.IMPORTANCE_LOW))
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this,channel) else Notification.Builder(this)
        startForeground(1,builder.setSmallIcon(android.R.drawable.ic_btn_speak_now).setContentTitle("Roomi is speaking").build())
        handler.postDelayed({ stopSelf(startId) },60000)
        val lang = intent?.getStringExtra("language") ?: "en-IN"
        val task = intent?.getStringExtra("task") ?: ""
        val message = when {
            intent?.getBooleanExtra("brief",false)==true -> task
            lang=="mixed" -> "हाय, बस एक gentle reminder. $task"
            lang=="hi-IN" -> "नमस्ते, बस आपको याद दिलाना था। $task"
            else -> "Hi there. Just a gentle reminder. $task"
        }
        queue.add(Triple(startId,message,lang))
        if (ready) speak() else if (engine == null) engine = TextToSpeech(this) { status ->
            handler.post {
                if (status != TextToSpeech.SUCCESS) { unavailable();stopSelf() } else {
                    ready = true
                    engine?.setOnUtteranceProgressListener(object: UtteranceProgressListener() {
                        override fun onStart(id: String) {}
                        override fun onDone(id: String) { stopSelf(id.toInt()) }
                        override fun onError(id: String) { stopSelf(id.toInt()) }
                    })
                    speak()
                }
            }
        }
        return START_NOT_STICKY
    }
    private fun unavailable(){
        android.widget.Toast.makeText(this,"Install an offline speech voice for this language.",android.widget.Toast.LENGTH_LONG).show()
    }
    private fun speak() {
        for ((id,task,lang) in queue) {
            val locale = java.util.Locale.forLanguageTag(if(lang=="mixed") "hi-IN" else lang)
            val local = engine?.voices?.filter { !it.isNetworkConnectionRequired && it.locale.language==locale.language &&
                TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty() }
                ?.maxByOrNull { if(it.locale==locale) 1 else 0 }
            if(local==null || engine?.setVoice(local)!=TextToSpeech.SUCCESS){
                unavailable()
                stopSelf(id)
                continue
            }
            if (engine?.speak(task,TextToSpeech.QUEUE_ADD,null,id.toString()) == TextToSpeech.ERROR) stopSelf(id)
        }
        queue.clear()
    }
    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        engine?.stop()
        engine?.shutdown()
        super.onDestroy()
    }
}
