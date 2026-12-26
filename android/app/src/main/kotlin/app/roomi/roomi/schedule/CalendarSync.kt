package app.roomi.roomi

import android.app.job.*
import android.content.*
import android.os.Build
import android.provider.CalendarContract
import org.json.JSONObject

// Match sets of times, never provider IDs. A move removes the old slot and adds another.
fun calendarPlan(starts:Set<Long>, excluded:Set<Long>, now:Long, lead:Int):Map<Long,Long> =
    starts.filter { it>now && it !in excluded }.associateWith { start ->
        val due=start-lead*60000L
        if(due>now) due else start
    }

object CalendarSync {
    private const val WATCH=711
    private const val PERIODIC=712
    private fun prefs(c:Context)=c.getSharedPreferences("smart",0)
    private fun enabled(c:Context)=prefs(c).getBoolean("autoCalendar",false)
    private fun watch(c:Context,jobs:JobScheduler){
        if(Build.VERSION.SDK_INT>=24)
            jobs.schedule(JobInfo.Builder(WATCH,ComponentName(c,CalendarJob::class.java))
                .addTriggerContentUri(JobInfo.TriggerContentUri(CalendarContract.CONTENT_URI,
                    JobInfo.TriggerContentUri.FLAG_NOTIFY_FOR_DESCENDANTS))
                .setTriggerContentUpdateDelay(1500).setTriggerContentMaxDelay(5000).build())
    }
    @Synchronized fun configure(c:Context,on:Boolean,lead:Int){
        require(lead in listOf(0,5,10,15,30,60,120,1440))
        prefs(c).edit().putBoolean("autoCalendar",on).putInt("lead",lead).apply()
        if(!on) stop(c) else register(c)
    }
    private fun stop(c:Context){
        val jobs=c.getSystemService(JobScheduler::class.java)
        jobs.cancel(WATCH);jobs.cancel(PERIODIC)
        val r=Reminders(c)
        r.rows().filter{it.optBoolean("automatic")}.forEach{r.remove(it.getInt("id"))}
    }
    @Synchronized fun register(c:Context,triggered:Boolean=false){
        if(!enabled(c))return
        val jobs=c.getSystemService(JobScheduler::class.java)
        if(triggered || jobs.allPendingJobs.none{it.id==WATCH})watch(c,jobs)
        if(jobs.allPendingJobs.none{it.id==PERIODIC})
            jobs.schedule(JobInfo.Builder(PERIODIC,ComponentName(c,CalendarJob::class.java))
                .setPeriodic(15*60000L).build())
    }
    @Synchronized fun dismiss(c:Context,id:Int){
        val r=Reminders(c)
        val slot=r.rows().firstOrNull{it.getInt("id")==id}?.optLong("slot")?:0L
        if(slot>0)prefs(c).edit().putBoolean("skip:$slot",true).apply()
        r.remove(id)
    }
    @Synchronized fun update(c:Context,s:Schedule=Schedule(c),delivery:Int?=null):List<Map<String,Any>>{
        if(!enabled(c))return if(delivery==null)s.calendarTimes() else emptyList()
        if(!s.canRead()){
            configure(c,false,prefs(c).getInt("lead",30))
            return emptyList()
        }
        val rows=s.calendarTimes()
        val starts=rows.filter{it["allDay"]!=true}.map{it["time"] as Long}.toSet()
        val r=Reminders(c)
        val existing=r.rows()
        val manual=existing.filterNot{it.optBoolean("automatic")}.mapNotNull{
            it.optString("bookingKey").substringAfter('|',"").toLongOrNull()
        }.toSet()
        val p=prefs(c)
        val now=System.currentTimeMillis()
        val skip=p.all.keys.filter{it.startsWith("skip:")}.map{it.substringAfter(':').toLong()}.toSet()
        for(t in skip)if(t<=now)p.edit().remove("skip:$t").apply()
        val lead=p.getInt("lead",30)
        val plan=calendarPlan(starts,manual+skip,now,lead).toMutableMap()
        val active=mutableMapOf<Long,Long>()
        for(row in existing.filter{it.optBoolean("automatic")}){
            val t=row.getLong("slot")
            val id=row.getInt("id")
            val due=row.getLong("time")
            // Leave a due alarm in place until its broadcast, even if Android batches it.
            val valid=(t in plan || (due==t && t in starts && t !in manual && t !in skip && now<=t+60000)) && row.getInt("lead")==lead && (due<=now || due==plan[t])
            if(id==delivery && row.getInt("lead")==lead && t in starts && t !in manual && t !in skip && due<=now+1000 && now<=t+60000){
                p.edit().putBoolean("skip:$t",true).apply()
                plan.remove(t)
                r.deliver(id)
            }else if(valid){
                plan.remove(t);active[t]=due
            }else r.remove(id)
        }
        if(Build.VERSION.SDK_INT>=31 && !r.alarm.canScheduleExactAlarms())throw SecurityException()
        for((t,due) in plan.toSortedMap()){
            if(active.size>=200)break
            val id=p.getInt("nextAuto",0)-1
            p.edit().putInt("nextAuto",id).apply()
            val title=if(due==t)"Calendar event starts now" else "Calendar event in $lead minutes"
            r.schedule(JSONObject().put("automatic",true).put("id",id).put("slot",t).put("lead",lead)
                .put("bookingKey","Calendar event|$t").put("time",due).put("title",title)
                .put("repeat",0).put("speak",true))
            active[t]=due
        }
        return rows.map{row->
            val t=row["time"] as Long
            if(t in active)row+mapOf("automatic" to true,"alert" to active.getValue(t))
            else row
        }
    }
}

class CalendarJob:JobService(){
    override fun onStartJob(params:JobParameters):Boolean{
        Thread{
            try{
                CalendarSync.register(this,params.triggeredContentAuthorities!=null)
                CalendarSync.update(this)
                android.os.Handler(mainLooper).post { Schedule.changed?.invoke() }
            }catch(_:Exception){ /* Retry on the periodic check. */ }
            finally{jobFinished(params,false)}
        }.start()
        return true
    }
    override fun onStopJob(params:JobParameters)=true
}
