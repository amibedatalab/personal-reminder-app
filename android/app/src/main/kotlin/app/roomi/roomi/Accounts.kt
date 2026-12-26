package app.roomi.roomi

import android.content.Context
import android.content.Intent

fun Context.activeAccount() = getSharedPreferences("settings",0).getString("account",null)
fun Context.localStore(name:String) = getSharedPreferences(name+"_"+(activeAccount()?:"signed_out"),0)

fun Context.switchAccount(next:String?){
    if(next!=null)require(java.util.UUID.fromString(next).toString()==next)
    synchronized(CalendarSync){
        val settings=getSharedPreferences("settings",0)
        val previous=activeAccount()
        if(previous==next && !settings.contains("demoSession"))return
        val before=Reminders(this)
        if(previous!=null) Schedule(this).calendar(false)
        val old=if(previous==null)getSharedPreferences("reminders",0) else before.prefs
        for(key in old.all.keys){
            val id=key.toIntOrNull()?:continue
            before.alarm.cancel(before.pending(id))
        }
        before.notifications.cancelAll()
        stopService(Intent(this,VoiceService::class.java))
        Schedule.clear()
        settings.edit().remove("demoSession").putString("account",next).apply()
        if(next!=null){
            val reminders=Reminders(this)
            reminders.rows().filter{it.optInt("repeat")==0 && it.optLong("time")<=System.currentTimeMillis()}
                .forEach{reminders.remove(it.getInt("id"))}
            reminders.restore()
        }
    }
}
