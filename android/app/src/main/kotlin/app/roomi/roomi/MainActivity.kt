package app.roomi.roomi

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.speech.RecognizerIntent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

class MainActivity: FlutterActivity() {
    private var schedule = lazy { Schedule(this) }
    private val smart get()=schedule.value
    private val worker=java.util.concurrent.Executors.newSingleThreadExecutor()
    private val scanner=java.util.concurrent.Executors.newSingleThreadExecutor()
    private fun importTicket(uri:Uri?,pdf:Boolean){
        if(smart.reading)return
        if(activeAccount()==null){
            Schedule.message="Sign in and select the ticket in Smart Schedule."
            return
        }
        val target=smart
        smart.reading=true
        Schedule.changed?.invoke()
        scanner.execute {
            val results=runCatching{TicketReader(contentResolver,assets).read(requireNotNull(uri),pdf)}.getOrNull()
            runOnUiThread {if(!isDestroyed && target===smart)target.imported(results)}
        }
    }
    private fun shared(source:Intent?) {
        if(source?.action!=Intent.ACTION_SEND)return
        val type=source.type.orEmpty()
        if(type=="text/plain"){
            val text=runCatching{source.getCharSequenceExtra(Intent.EXTRA_TEXT)}.getOrNull()
            smart.acceptText(text?:"",true)
        }else if(type=="application/pdf"||type.startsWith("image/")){
            val uri=runCatching{source.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)?:source.clipData?.getItemAt(0)?.uri}.getOrNull()
            importTicket(uri,type=="application/pdf")
        }
        source.replaceExtras(null as android.os.Bundle?)
        source.clipData=null
        setIntent(Intent(this,MainActivity::class.java))
    }
    override fun onActivityResult(requestCode:Int,resultCode:Int,data:Intent?){
        super.onActivityResult(requestCode,resultCode,data)
        if(requestCode in 91..92 && resultCode==RESULT_OK)importTicket(data?.data,requestCode==92)
    }
    override fun onNewIntent(intent:Intent){
        super.onNewIntent(intent)
        shared(intent)
    }
    private var pendingVoice: Pair<Intent,MethodChannel.Result>? = null
    private lateinit var channel: MethodChannel
    private var dictation: Dictation? = null
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if(activeAccount()!=null)Reminders(this).restore()
        val settings = getSharedPreferences("settings",0)

        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,"roomi")
        shared(intent)
        Schedule.changed={channel.invokeMethod("smartChanged",null)}
        channel.setMethodCallHandler { call, reply ->
            try {
                val tasks=localStore("todos")
                val reminders=Reminders(this)
                when(call.method) {
                    "pickTicket" -> {
                        val pdf=call.arguments=="pdf"
                        startActivityForResult(Intent(Intent.ACTION_GET_CONTENT).apply{
                            type=if(pdf)"application/pdf" else "image/*"
                            addCategory(Intent.CATEGORY_OPENABLE)
                            putExtra(Intent.EXTRA_LOCAL_ONLY,true)
                        },if(pdf)92 else 91)
                        reply.success(null)
                    }
                    "finance" -> {
                        val text=call.arguments as String
                        if(activeAccount()==null)reply.error("session","Please log in.",null)
                        else worker.execute {
                            val report=runCatching { FinanceReport.parseLines(text) }.getOrNull()
                            runOnUiThread {
                                if(report==null)reply.error("finance","Could not parse these alerts.",null)
                                else reply.success(report)
                            }
                        }
                    }
                    "smart" -> {
                        val snapshot=smart.snapshot()
                        worker.execute {
                            val rows=runCatching{CalendarSync.register(this);CalendarSync.update(this,smart)}
                            runOnUiThread {reply.success(snapshot+mapOf("calendarRows" to rows.getOrDefault(emptyList()),"calendarError" to rows.isFailure))}
                        }
                    }
                    "review" -> {smart.review(call.argument<String>("key")!!,call.argument<String>("action")!!);reply.success(null)}
                    "calendar" -> {
                        val on=call.arguments as Boolean
                        if(on && checkSelfPermission(android.Manifest.permission.READ_CALENDAR)!=android.content.pm.PackageManager.PERMISSION_GRANTED)
                            requestPermissions(arrayOf(android.Manifest.permission.READ_CALENDAR),83)
                        else smart.calendar(on)
                        reply.success(null)
                    }
                    "list" -> reply.success(reminders.rows().map { row ->
                        row.keys().asSequence().associateWith { row.get(it) }
                    })
                    "remove" -> {
                        CalendarSync.dismiss(this,call.arguments as Int)
                        reply.success(null)
                    }
                    "setSession" -> {
                        val next=call.arguments as String?
                        val changed=next!=activeAccount()
                        switchAccount(next)
                        if(changed)schedule=lazy { Schedule(this) }
                        reply.success(null)
                    }
                    "preferences" -> reply.success(settings.getString("speechMode","auto"))
                    "language" -> {
                        settings.edit().putString("speechMode",call.arguments as String).apply()
                        reply.success(null)
                    }
                    "todos" -> reply.success(tasks.all.values.map {
                        val row = JSONObject(it as String)
                        row.keys().asSequence().associateWith { key -> row.get(key) }
                    })
                    "task" -> {
                        val row = JSONObject(call.arguments as Map<*,*>)
                        val key = row.getString("key")
                        if(row.optBoolean("delete")) tasks.edit().remove(key).apply()
                        else tasks.edit().putString(key,row.toString()).apply()
                        reply.success(null)
                    }
                    "brief" -> {
                        startService(Intent(this,VoiceService::class.java)
                            .putExtra("brief",true)
                            .putExtra("language",call.argument<String>("language"))
                            .putExtra("task",call.argument<String>("text")))
                        reply.success(null)
                    }
                    "stopVoice", "cancelVoice" -> {
                        pendingVoice?.second?.success(null)
                        pendingVoice = null
                        if(call.method=="stopVoice") dictation?.stop() else dictation?.cancel()
                        reply.success(null)
                    }
                    "interpretVoice" -> {
                        val phrase=call.arguments as String
                        scanner.execute {
                            val intent=runCatching{LocalLanguage.load(assets).use{it.intent(phrase)}}.getOrDefault("unknown")
                            runOnUiThread{if(!isDestroyed)reply.success(intent)}
                        }
                    }
                    "voice" -> {
                        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                            .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS,true)
                        if(call.arguments != "auto") {
                            intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE,call.arguments as String)
                        } else if(Build.VERSION.SDK_INT >= 34) {
                            val languages = arrayListOf("hi-IN","en-IN","en-US")
                            intent.putExtra(RecognizerIntent.EXTRA_ENABLE_LANGUAGE_DETECTION,true)
                                .putStringArrayListExtra(RecognizerIntent.EXTRA_LANGUAGE_DETECTION_ALLOWED_LANGUAGES,languages)
                                .putExtra(RecognizerIntent.EXTRA_ENABLE_LANGUAGE_SWITCH,RecognizerIntent.LANGUAGE_SWITCH_BALANCED)
                                .putStringArrayListExtra(RecognizerIntent.EXTRA_LANGUAGE_SWITCH_ALLOWED_LANGUAGES,languages)
                        }
                        if (dictation != null || pendingVoice != null) {
                            reply.error("busy","Already listening.",null)
                        } else if (checkSelfPermission(android.Manifest.permission.RECORD_AUDIO) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                            pendingVoice = intent to reply
                            requestPermissions(arrayOf(android.Manifest.permission.RECORD_AUDIO),81)
                        } else beginVoice(intent,reply)
                    }
                    "autoCalendar","save", "approveAlert" -> {
                        if(call.method=="autoCalendar" && call.argument<Boolean>("on")==false){
                            CalendarSync.configure(this,false,call.argument<Int>("lead")!!)
                            reply.success(null)
                        }else
                        if (!reminders.notifications.areNotificationsEnabled()) {
                            if (Build.VERSION.SDK_INT >= 33 && !shouldShowRequestPermissionRationale(android.Manifest.permission.POST_NOTIFICATIONS) &&
                                !getSharedPreferences("settings",0).getBoolean("asked",false)) {
                                getSharedPreferences("settings",0).edit().putBoolean("asked",true).apply()
                                requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS),82)
                            } else startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:$packageName")))
                            reply.error("permission","Enable notifications, then save again.",null)
                        } else if (Build.VERSION.SDK_INT >= 31 && !reminders.alarm.canScheduleExactAlarms()) {
                            startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,Uri.parse("package:$packageName")))
                            reply.error("permission","Allow alarms & reminders, then save again.",null)
                        } else if(call.method=="autoCalendar"){
                            require(smart.canRead())
                            CalendarSync.configure(this,true,call.argument<Int>("lead")!!)
                            reply.success(null)
                        } else {
                            val existing = if(call.method=="approveAlert")
                                reminders.rows().firstOrNull{it.optString("bookingKey")==call.argument<String>("key")}?.getInt("id")
                                else call.argument<Int>("id")
                            val id = existing ?: (settings.getInt("lastId",100) + 1)
                            if(existing == null) settings.edit().putInt("lastId",id).apply()
                            if(call.method=="approveAlert"){
                                val key=call.argument<String>("key")!!
                                val source=smart.approval(key)
                                val b=if(source.dateOnly){
                                    val chosen=call.argument<Number>("chosen")!!.toLong()
                                    val day=java.text.SimpleDateFormat("yyyyMMdd",java.util.Locale.ROOT)
                                    require(day.format(java.util.Date(chosen))==day.format(java.util.Date(source.start)))
                                    source.copy(start=chosen,dateOnly=false).also{selected->
                                        require(reminders.rows().none{it.optString("bookingKey")==selected.key}){"A reminder already exists for this time."}
                                    }
                                }else source
                                val lead=call.argument<Int>("lead")!!
                                val time=b.start-lead*60000L
                                require(lead in listOf(0,5,10,15,30,60,120,1440)&&time>System.currentTimeMillis()){"Please choose a later reminder."}
                                val clock=android.text.format.DateFormat.getTimeFormat(this).format(java.util.Date(b.start))
                                val custom=call.argument<String>("title")?.trim()?.takeIf{it.isNotEmpty()}
                                val title=custom ?: if(source.dateOnly)"Check ${b.category.lowercase()} today" else if(lead==1440)"${b.category} tomorrow at $clock" else if(lead==0)"${b.category} starts now" else "${b.category} in $lead minutes"
                                reminders.schedule(JSONObject().put("id",id).put("title",title).put("time",time)
                                    .put("customTitle",custom!=null).put("repeat",0).put("speak",call.argument<Boolean>("speak")?:true).put("bookingKey",b.key))
                                if(b.category!="Calendar event")smart.review(key,"approve",b)
                            }else {
                                val row=JSONObject(call.arguments as Map<*,*>).put("id",id)
                                if(id>=0)reminders.schedule(row)
                                else synchronized(CalendarSync){
                                    val original=reminders.rows().firstOrNull{it.getInt("id")==id && it.optBoolean("automatic")}
                                    require(original!=null && original.optString("bookingKey")==row.optString("bookingKey")){"Calendar changed. Refresh and try again."}
                                    if(row.getLong("time")==original.getLong("time") && row.getInt("repeat")==0){
                                        reminders.schedule(row.put("automatic",true).put("slot",original.getLong("slot")).put("lead",original.getInt("lead")))
                                    }else{
                                        // Negative IDs go through calendar revalidation. A manual alarm needs a positive ID.
                                        val manualId=settings.getInt("lastId",100)+1
                                        settings.edit().putInt("lastId",manualId).apply()
                                        reminders.schedule(row.put("id",manualId))
                                        CalendarSync.dismiss(this,id)
                                    }
                                }
                            }
                            reply.success(null)
                        }
                    }
                    else -> reply.notImplemented()
                }
            } catch(e:Exception) {
                reply.error("android",if(call.method=="voice") "Speech recognition unavailable. Try typing." else e.message,null)
            }
        }
    }
    private fun beginVoice(intent:Intent, reply:MethodChannel.Result) {
        dictation = Dictation(this,intent,channel) { text,error ->
            dictation = null
            if(error!=null) reply.error("voice",error,null) else reply.success(text)
        }
        dictation?.start()
    }

    override fun onRequestPermissionsResult(code:Int, permissions:Array<out String>, results:IntArray) {
        super.onRequestPermissionsResult(code,permissions,results)
        if(code==83){
            smart.calendar(results.firstOrNull()==android.content.pm.PackageManager.PERMISSION_GRANTED)
            Schedule.changed?.invoke()
            return
        }
        if(code!=81) return
        val request = pendingVoice ?: return
        pendingVoice = null
        if(results.firstOrNull()==android.content.pm.PackageManager.PERMISSION_GRANTED)
            beginVoice(request.first,request.second)
        else request.second.error("permission","Please allow microphone access for Roomi in Android settings.",null)
    }

    override fun onPause() {
        dictation?.cancel()
        super.onPause()
    }

    override fun onDestroy() {
        dictation?.cancel()
        pendingVoice?.second?.success(null)
        pendingVoice = null
        Schedule.changed=null
        scanner.shutdownNow()
        worker.shutdownNow()
        super.onDestroy()
    }
}
