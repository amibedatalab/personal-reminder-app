package app.roomi.roomi

import java.util.Calendar
import java.util.Locale
import java.text.Normalizer

// A suggested title is transient until the user reviews and approves it.
data class Booking(val category:String,val start:Long,val dateOnly:Boolean=false,val suggestedTitle:String?=null,val entryId:String?=null) {
    val key get() = "$category|$start"+(if(dateOnly)"|day" else "")+(entryId?.let{"|$it"}?:"")
    companion object {
        private val labels = linkedMapOf(
            "Show" to Regex("movie|cinema|screening|concert|showtime|show\\b|फिल्म|शो"),
            "Appointment" to Regex("appointment|consultation|अपॉइंटमेंट"),
            "Flight" to Regex("flight|boarding|उड़ान"),
            "Train" to Regex("\\btrain\\b|ट्रेन"),
            "Stay" to Regex("check.in|hotel"),
            "Meeting" to Regex("meeting|मीटिंग"),
            "Delivery" to Regex("delivery|डिलीवरी"),
            "Booking" to Regex("booking|reservation|ticket|बुकिंग")
        )
        private val deny = Regex("otp|o[ .-]?t[ .-]?p|सत्यापन|passcode|access code|auth code|authentication|authorize|one[ -]?time|passcode|password|verification|security code|\\bpin\\b|\\bcvv\\b|bank|debit|credit|upi|login|cancel|reschedul|postpon|refund|ओटीपी|रद्द|पासवर्ड")
        private val clock = Regex("""(?<![\d:/-])(\d{1,2})(?::([0-5]\d))?\s*([ap]\.?m\.?)?(?![\d:/-])""")
        private val months = listOf("jan","feb","mar","apr","may","jun","jul","aug","sep","oct","nov","dec")
        private val date = Regex("""\b(?:(\d{4})-(\d{1,2})-(\d{1,2})|(\d{1,2})[ /.-]+(\d{1,2}|[a-z]{3,9})(?:[, /.-]+(\d{4}))?|((?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*) +(\d{1,2})(?:,? +(\d{4}))?)\b""")
        private val sensitive=Regex("""\botp\b|o[ .-]?t[ .-]?p|one[ -]?time|passcode|password|verification|security code|access code|auth code|\bpin\b|\bcvv\b|ओटीपी|पासवर्ड|cancelled|canceled|reschedul|postpon|refund|रद्द|already delivered|order delivered""")
        // Only the date directly attached to an event label can outrank other dates.
        private val anchor=Regex("""\b(delivery|deliver(?:ed)? by|arriv(?:es|ing|al)|expected on|due date|due by|appointment|meeting|show date|departure|check.in|event date|pickup|pick up)\b[\s:,-]*(?:(?:expected|scheduled|date|by|on|for|is|before|at)[\s:,-]+){0,3}(?:(?:mon|tue|wed|thu|fri|sat|sun)[a-z]*[.,\s]+)?""")
        private val relative=Regex("""^(today|tomorrow)\b""")
        private fun candidate(kind:String,day:String,tail:String,now:Long):Booking? {
            val time=Regex("""^[\s,.-]*(?:(?:at|by|from|time)\s*:?\s*)?(\d{1,2}(?::\d\d)?\s*(?:[ap]\.?m\.?)?)(?![\d:/-])""")
                .find(tail)?.groupValues?.get(1)?.trim()?.takeIf{':' in it || 'm' in it}
            val result=parse("ticket $day at "+(time?:"23:59"),now)?:return null
            return result.copy(category=kind,dateOnly=time==null)
        }
        // Bound inference per page and score the nearby language, not the date digits.
        internal fun sensitiveText(raw:String)=sensitive.containsMatchIn(raw.lowercase(Locale.ROOT))
        internal fun localized(input:String):String{
            var t=Normalizer.normalize(input,Normalizer.Form.NFC).lowercase(Locale.ROOT)
                .map{if(it in '०'..'९') '0'+(it-'०') else it}.joinToString("")
            val names=listOf("जनवरी","फरवरी|फ़रवरी","मार्च","अप्रैल|अप्रेल","मई","जून","जुलाई","अगस्त","सितंबर|सितम्बर","अक्टूबर|अक्तूबर","नवंबर|नवम्बर","दिसंबर|दिसम्बर")
            names.forEachIndexed{i,name->t=t.replace(Regex(name),months[i])}
            t=t.replace(Regex("""(?<!\p{L})(?:आज|aaj)(?!\p{L})"""),"today")
                .replace(Regex("""(?<!\p{L})(?:कल|kal)(?!\p{L})"""),"tomorrow")
            return Regex("""(?:को[ ]+)?(सुबह|शाम|रात|दोपहर|subah|shaam|sham|raat|dopahar)\s*(\d{1,2})(:\d\d)?\s*(?:बजे|baje)""").replace(t){
                val part=if(it.groupValues[1] in listOf("सुबह","subah"))"am" else "pm"
                "at "+it.groupValues[2]+it.groupValues[3]+part
            }
        }
        fun understand(raw:String,now:Long=System.currentTimeMillis(),language:()->LocalLanguage):Booking? {
            val text=localized(raw.take(12000))
                .replace(Regex("""(\d{1,2})(?:st|nd|rd|th)\b"""),"$1")
            if(sensitive.containsMatchIn(text.replace(Regex("""\s+""")," ")))return null
            val known=fromTicket(text,now)
            if(Regex("""\b(?:cvv|login|authorize|authentication|verification|passcode|password)\b|सत्यापन""").containsMatchIn(text))return null
            if(known!=null && known.category !in setOf("Booking","Event","Due date"))return known
            val pattern=Regex("""\b(?:today|tomorrow|\d{4}-\d{1,2}-\d{1,2}|\d{1,2}[ /.-]+(?:\d{1,2}|(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*)(?:[, /.-]+\d{4})?|(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]* +\d{1,2}(?:,? +\d{4})?)\b""")
            val matches=pattern.findAll(text).take(9).toList()
            if(matches.isEmpty() || matches.size>8)return known
            val ranked=matches.mapIndexedNotNull{index,m->
                val end=m.range.last+1
                val before=text.substring(matches.getOrNull(index-1)?.range?.last?.plus(1)?:0,m.range.first)
                val after=text.substring(end,matches.getOrNull(index+1)?.range?.first?:text.length)
                val proposal=candidate("Event",m.value,after,now)?:return@mapIndexedNotNull null
                val line=before.substringAfterLast('\n').trim()
                val context=(if(line.length<5)before.trim().lines().takeLast(2).joinToString(" ") else line)
                    .takeLast(135)+" "+after.substringBefore('\n').take(70)
                val clean=context.replace(Regex("""\S+@\S+|https?://\S+|[^\p{L}\p{M}]+""")," ").trim()
                if(clean.length<4)return@mapIndexedNotNull null
                val (label,score)=language().score(clean)
                if(label in setOf("Past","Ignore") || score<0.29)return@mapIndexedNotNull null
                proposal.copy(category=if(score<0.39)"Event" else label) to score
            }.sortedByDescending{it.second}.distinctBy{it.first.start}
            if(ranked.size>1 && ranked[0].second-ranked[1].second<0.06)return known
            return ranked.firstOrNull()?.first?:known
        }
        fun fromTicket(raw:String,now:Long=System.currentTimeMillis()):Booking?{
            val text=raw.lowercase(Locale.ROOT)
                .replace(Regex("""^\s*\d{1,2}:\d{2}(?=\s)""")," ")
                .replace(Regex("""(\d{1,2})(?:st|nd|rd|th)\b"""),"$1")
                .replace(Regex("""\s+""")," ")
            if(sensitive.containsMatchIn(text))return null
            val anchors=anchor.findAll(text).mapNotNull{m->
                val rest=text.substring(m.range.last+1)
                val day=relative.find(rest)?.value?:date.matchAt(rest,0)?.value?:return@mapNotNull null
                val label=m.groupValues[1]
                val type=when{
                    label.startsWith("deliver") || label.startsWith("arriv") -> "Delivery"
                    label.startsWith("due")->"Due date"
                    label.startsWith("pick")->"Pickup"
                    else->labels.entries.firstOrNull{it.value.containsMatchIn(label)}?.key
                        ?:labels.entries.firstOrNull{it.value.containsMatchIn(text)}?.key?:"Event"
                }
                candidate(type,day,rest.drop(day.length),now)?.let{ it to (if(label=="delivery" && m.value.trim()==label)0 else 1) }
            }.distinct().toList()
            val ranked=anchors.filterNot{it.first.category=="Delivery" && (text.contains("flight")||text.contains("train"))}
            val best=ranked.maxOfOrNull{it.second}
            val primary=ranked.filter{it.second==best}.map{it.first}.distinct()
            if(primary.size>1)return null
            val focus=primary.singleOrNull()
            if(focus!=null && (!focus.dateOnly || focus.category in listOf("Delivery","Pickup","Due date")))return focus
            if(deny.containsMatchIn(text))return focus
            val kind=labels.entries.firstOrNull{it.value.containsMatchIn(text)}?.key?:return focus
            // Never guess a departure from an unrelated arrival or purchase time.
            val explicit=Regex("""\b(?:departure|departs?|show\s*time|appointment time|starts? at|check.in time)\s*[:\-]?\s*(\d{1,2}(?::\d\d)?\s*(?:[ap]\.?m\.?)?)""")
                .findAll(text).map{it.groupValues[1].trim()}.filter{it.contains(':')||it.contains('m')}.distinct().singleOrNull()
            val normalized=if(explicit==null)text else clock.replace(text){
                if(it.groupValues[2]!=""||it.groupValues[3]!="")" " else it.value
            }+" at $explicit"
            val parsed=parse("ticket $normalized",now)?.copy(category=kind)
            if(parsed!=null)return parsed
            if(focus!=null)return focus
            if(clock.findAll(text).any{it.groupValues[2]!=""||it.groupValues[3]!=""})return null
            val day=date.findAll(text).map{it.value}.distinct().singleOrNull()?:return null
            return candidate(kind,day,"",now)
        }
        fun parse(raw:CharSequence,now:Long=System.currentTimeMillis(),received:Long=now,allowDistant:Boolean=false):Booking? {
            if(raw.length !in 1..8192)return null
            val text=raw.toString().lowercase(Locale.ROOT)
            if(deny.containsMatchIn(text))return null
            if(!Regex("confirm|booked|scheduled|reserved|ticket|appointment|बुकिंग|कन्फर्म").containsMatchIn(text))return null
            val category=labels.entries.firstOrNull{it.value.containsMatchIn(text)}?.key ?: return null
            val time=clock.findAll(text).filter{it.groupValues[2]!="" || it.groupValues[3]!=""}.singleOrNull()?.groupValues ?: return null
            var hour=time[1].toInt()
            if(time[3].isNotEmpty()){
                if(hour !in 1..12)return null
                hour=hour%12+if(time[3].startsWith("p"))12 else 0
            }
            val cal=Calendar.getInstance().apply{timeInMillis=received;isLenient=false}
            when {
                Regex("\\btomorrow\\b|कल").containsMatchIn(text)->cal.add(Calendar.DAY_OF_YEAR,1)
                Regex("\\btoday\\b|आज").containsMatchIn(text)->Unit
                else->{
                    val candidates=date.findAll(text).mapNotNull{m->
                        val g=m.groupValues
                        val month=g[2].ifEmpty{g[5]}.ifEmpty{g[7]}
                        val number=month.toIntOrNull()?: (months.indexOf(month.take(3))+1)
                        if(number !in 1..12)null else Triple(g[1].ifEmpty{g[6]}.ifEmpty{g[9]}.toIntOrNull()?:cal.get(Calendar.YEAR),number,g[3].ifEmpty{g[4]}.ifEmpty{g[8]}.toInt())
                    }.singleOrNull()?:return null
                    cal.set(candidates.first,candidates.second-1,candidates.third)
                    // A yearless January confirmation received in December refers to next year.
                    if(candidates.first==Calendar.getInstance().apply{timeInMillis=received}.get(Calendar.YEAR)
                        && candidates.second<=2 && Calendar.getInstance().apply{timeInMillis=received}.get(Calendar.MONTH)>=10
                        && !Regex("""\b(?:19|20)\d{2}\b""").containsMatchIn(text)){
                        cal.set(Calendar.YEAR,candidates.first+1)
                    }
                }
            }
            cal.set(Calendar.HOUR_OF_DAY,hour)
            cal.set(Calendar.MINUTE,time[2].toIntOrNull()?:0)
            cal.set(Calendar.SECOND,0)
            cal.set(Calendar.MILLISECOND,0)
            val start=runCatching{cal.timeInMillis}.getOrNull()?:return null
            if(start<=now || start-now>(if(allowDistant)3660L else 366L)*86400000)return null
            return Booking(category,start)
        }
    }
}
