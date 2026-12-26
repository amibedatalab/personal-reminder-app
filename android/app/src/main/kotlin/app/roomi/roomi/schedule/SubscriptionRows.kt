package app.roomi.roomi

import java.util.Locale

/** OCR order can be column-first. Use geometry, not the order returned by ML Kit. */
data class Cell(val text:String, val x:Int, val y:Int, val height:Int)

object SubscriptionRows {
    private val header=Regex("""(?i)^(subscription|service|product|plan|membership|item|name|सदस्यता|सेवा)(?: name)?[\s↑↓↕]*$""")
    private val billing=Regex("""(?i)\b(billing date|next billing|renewal date|expiry date|expiration date|next payment|renews? on)\b|बिलिंग""")
    private val status=Regex("""(?i)^(?:auto[ -]?)?(?:renews?|expires?|ends?|bills?|next payment|next charge|renewal|expiry|समाप्त|नवीनीकरण)(?: on)?\b""")
    private val unsafe=Regex("""(?i)@|://|www\.|[\p{L}\d]\s*\.\s*[a-z]{2,}\b|\d{4}|[₹$€£#]|(?:account|address|email|phone|contact|customer|invoice|order|user|member id|password|manage|cancel|payment|price|paid|total|page size)\b""")
    private val date=Regex("""(?i)(?<!\d)(?:\d{4}-\d{1,2}-\d{1,2}|\d{1,2}[./-]\d{1,2}[./-]\d{4}|\d{1,2} [a-z]{3,9},? \d{4}|[a-z]{3,9} \d{1,2},? \d{4})(?!\d)""")
    // OCR often drops a small leading dot from an uppercase domain extension.
    private val extension=Regex("""^([A-Z]{2,6})\s+(?i:domain)(?:\s+name)?$""")
    private fun label(cell:Cell):Boolean{
        val value=cell.text
        return value.length in 2..72 && value.count{it.isLetter()}>=2 &&
            !unsafe.containsMatchIn(value) && !header.matches(value) &&
            !status.containsMatchIn(value) && !billing.containsMatchIn(value)
    }

    // Null means this is not a subscription table. An empty table must not
    // fall through to a single payment prediction from an unrelated date.
    fun extract(cells:List<Cell>,now:Long=System.currentTimeMillis()):List<Booking>?{
        if(cells.size>1200)return null
        val fields=cells.sortedBy{it.y}
        val heading=fields.firstOrNull{header.matches(it.text)}
        val bill=fields.firstOrNull{billing.containsMatchIn(it.text)}
        val statuses=fields.filter{status.containsMatchIn(it.text)}
        if((heading==null || bill==null) && statuses.size<2)return null
        if(Booking.sensitiveText(fields.joinToString(" "){it.text}))return emptyList()
        val dates=fields.mapNotNull{cell->
            val value=Booking.localized(cell.text).replace(Regex("""\s*-\s*"""),"-")
            val day=date.findAll(value).singleOrNull()?.value?:return@mapNotNull null
            if(bill!=null && (cell.y<=bill.y || kotlin.math.abs(cell.x-bill.x)>6*cell.height))return@mapNotNull null
            cell to day
        }
        if(dates.isEmpty())return if(bill!=null && heading!=null)emptyList() else null
        val result=mutableListOf<Booking>()
        for((index,pair) in dates.withIndex()){
            val (cell,day)=pair
            val h=cell.height.coerceAtLeast(1)
            val prev=dates.getOrNull(index-1)?.first?.y?:Int.MIN_VALUE
            val mark=statuses.lastOrNull{it.y>prev && it.y in cell.y-3*h..cell.y+h/2 &&
                kotlin.math.abs(it.x-cell.x)<6*h}
            if(mark==null && bill==null)continue
            val anchor=mark?.y?:cell.y
            val candidates=fields.filter {
                it.y>prev && it.y> (heading?.y?:-1) &&
                    it.y in anchor-h..cell.y+h/2 && it!==cell && it!==mark &&
                    (if(heading!=null) kotlin.math.abs(it.x-heading.x)<=3*h else it.x<cell.x-h) &&
                    label(it)
            }
            val name=candidates.minByOrNull{kotlin.math.abs(it.y-anchor)}?.text
            val kind=if(mark?.text?.lowercase(Locale.ROOT)?.let{it.startsWith("expir")||it.startsWith("end")||it.startsWith("समाप्त")}==true)
                "Expiration" else "Renewal"
            val booking=Booking.parse("ticket $day at 23:59",now,allowDistant=true)?:continue
            val title=name?.let{
                val product=if(extension.matches(it))".$it" else it
                if(kind=="Expiration")"$product expires" else "$product renewal"
            }
            result.add(booking.copy(category=kind,dateOnly=true,suggestedTitle=title))
        }
        return result.distinct()
    }
}
