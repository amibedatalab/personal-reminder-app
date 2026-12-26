package app.roomi.roomi

import android.content.*
import android.content.pm.PackageManager
import android.provider.CalendarContract.Instances
import java.util.Calendar

class Schedule(private val context:Context) {
    private val config=context.localStore("smart")
    private val events=context.localStore("eventTimes")
    private val signed get()=context.activeAccount()!=null
    private val calendarAllowed get()=context.checkSelfPermission(android.Manifest.permission.READ_CALENDAR)==PackageManager.PERMISSION_GRANTED
    companion object {
        // Suggestions live only until process exit or review.
        private val pending=linkedMapOf<String,Booking>()
        var changed:(()->Unit)?=null
        var message:String?=null
        fun clear(){pending.clear();message=null}
    }

    fun acceptText(text:CharSequence, shared:Boolean=false){
        val booking=Booking.parse(text)
        if(booking!=null && !events.contains(booking.key)){
            pending[booking.key]=booking

        }
        if(shared)message=when{
            booking==null->"No clear booking found. Check for a date and one start time."
            events.contains(booking.key)->"Already in Smart Schedule."
            else->"Booking found. Review it in Smart Schedule."
        }
        if(shared||booking!=null)changed?.invoke()
    }

    var reading=false
    fun imported(results:Set<Booking>?){
        reading=false
        if(!signed)return
        var count=0
        val current=Reminders(context).rows()
        for(source in results.orEmpty()){
            val b=if(source.suggestedTitle!=null){
                val day=java.text.SimpleDateFormat("yyyyMMdd",java.util.Locale.ROOT)
                if(pending.values.any{it.start==source.start && it.suggestedTitle==source.suggestedTitle} ||
                    current.any{it.optString("title")==source.suggestedTitle && day.format(java.util.Date(it.optLong("time")))==day.format(java.util.Date(source.start))})continue
                source.copy(entryId=java.util.UUID.randomUUID().toString())
            }else source
            if(!events.contains(b.key)&&!pending.containsKey(b.key)){pending[b.key]=b;count++}
        }
        message=when{
            results==null->"Unable to read the file. Try a clear screenshot or an unlocked PDF up to 20 pages."
            results.isEmpty()->"No clear upcoming event found. Try cropping to the event and date."
            count==0->"Already in Smart Schedule."
            else->"Found $count. Check the date and time before approving."
        }
        changed?.invoke()
    }
    @Volatile private var calendarSlots=emptySet<Long>()
    fun canRead()=signed && calendarAllowed && config.getBoolean("calendar",false)
    fun calendar(on:Boolean){
        config.edit().putBoolean("calendar",on).apply()
        if(!on)CalendarSync.configure(context,false,config.getInt("lead",30))
    }
    fun approval(key:String):Booking{
        if(key.startsWith("Calendar event|")){
            val time=key.substringAfter('|').toLong()
            require(signed && calendarAllowed && config.getBoolean("calendar",false) && time in calendarSlots && time>System.currentTimeMillis()){"Refresh your calendar and try again."}
            return Booking("Calendar event",time)
        }
        val booking=pending[key]
        require(signed && booking!=null && booking.start>System.currentTimeMillis()){"Booking expired or already reviewed."}
        return booking
    }
    fun review(key:String,action:String,chosen:Booking?=null){
        if(!signed)return
        val booking=pending.remove(key)?.let{chosen?:it}
        if(action=="approve"&&booking!=null&&!booking.dateOnly&&booking.start>System.currentTimeMillis())
            events.edit().putBoolean(booking.key,true).apply()
        if(action=="remove"){
            events.edit().remove(key).apply()
            val reminders=Reminders(context)
            reminders.rows().filter{it.optString("bookingKey")==key}.forEach{reminders.remove(it.getInt("id"))}
        }
    }
    fun snapshot():Map<String,Any>{
        if(!signed)return emptyMap()
        val now=System.currentTimeMillis()
        val list=mutableListOf<Map<String,Any>>()
        val alerts=Reminders(context).rows().associateBy{it.optString("bookingKey")}
        for(key in events.all.keys){
            val time=key.substringAfter('|').substringBefore('|').toLongOrNull()?:continue
            if(time<now){events.edit().remove(key).apply();continue}
            list.add(mapOf("title" to key.substringBefore('|'),"time" to time,"key" to key,"alert" to (alerts[key]?.optLong("time")?:0L)))
        }
        pending.entries.removeAll{it.value.start<now}
        for(b in pending.values)list.add(mapOf("title" to (b.suggestedTitle?:b.category),"subscription" to (b.suggestedTitle!=null),"time" to b.start,"key" to b.key,"pending" to true,"dateOnly" to b.dateOnly))
        val status=message.orEmpty()
        message=null
        return mapOf("reading" to reading,"entries" to list,"calendar" to (config.getBoolean("calendar",false)&&calendarAllowed),
            "autoCalendar" to config.getBoolean("autoCalendar",false),"lead" to config.getInt("lead",30),"message" to status)
    }

    fun calendarTimes():List<Map<String,Any>>{
        if(!signed||!calendarAllowed||!config.getBoolean("calendar",false))return emptyList()
        val now=System.currentTimeMillis()
        val midnight=Calendar.getInstance().apply{
            add(Calendar.DAY_OF_YEAR,7)
            set(Calendar.HOUR_OF_DAY,0);set(Calendar.MINUTE,0);set(Calendar.SECOND,0);set(Calendar.MILLISECOND,0)
        }.timeInMillis
        val result=mutableListOf<Map<String,Any>>()
        val alerts=Reminders(context).rows().associateBy{it.optString("bookingKey")}
        fun localDay(value:Long):Long{
            val utc=Calendar.getInstance(java.util.TimeZone.getTimeZone("UTC")).apply{timeInMillis=value}
            return Calendar.getInstance().apply{clear();set(utc.get(Calendar.YEAR),utc.get(Calendar.MONTH),utc.get(Calendar.DAY_OF_MONTH))}.timeInMillis
        }
        Instances.query(context.contentResolver,arrayOf(Instances.BEGIN,Instances.END,Instances.ALL_DAY,Instances.STATUS,Instances.SELF_ATTENDEE_STATUS),now-86400000L,midnight+86400000L)?.use{cursor->
            while(cursor.moveToNext()){
                val all=cursor.getInt(2)==1
                val begin=if(all)localDay(cursor.getLong(0)) else cursor.getLong(0)
                val end=if(all)localDay(cursor.getLong(1)) else cursor.getLong(1)
                if(cursor.getInt(4)==android.provider.CalendarContract.Attendees.ATTENDEE_STATUS_DECLINED||cursor.getInt(3)==Instances.STATUS_CANCELED||end<=now||begin>=midnight)continue
                val key="Calendar event|$begin"
                result.add(mapOf("title" to "Calendar event","time" to begin,"key" to key,"calendar" to true,
                    "alert" to (alerts[key]?.optLong("time")?:0L),"allDay" to all))
            }
        } ?: error("Calendar unavailable")
        calendarSlots=result.map{it["time"] as Long}.toSet()
        return result.distinctBy{it["key"]}
    }
}
