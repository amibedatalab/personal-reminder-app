package app.roomi.roomi

import java.util.Locale

// All matching and duplicate detection happens in memory for one report.
class FinanceReport {
    private val banks=mapOf("hdfc" to "HDFC","icici" to "ICICI","sbi" to "SBI","state bank" to "SBI",
        "axis" to "Axis","kotak" to "Kotak","idfc" to "IDFC","pnb" to "PNB","indusind" to "IndusInd",
        "yes bank" to "Yes Bank","canara" to "Canara","bank of baroda" to "Bank of Baroda","bob" to "Bank of Baroda")
    private val patterns=banks.map{Regex("\\b"+it.key+"\\b") to it.value}
    private val excluded=Regex("""otp|o[ .-]?t[ .-]?p|one[ -]?time|verification|passcode|password|\bpin\b|declin|failed|unsuccessful|pending|revers|refund|request|overdue|payment due|due date|statement generated|reward|cashback|mandate|autopay|will be|scheduled|ओटीपी""")
    private val amount=Regex("""(?:₹|rs\.?|inr)\s*:?\s*(\d[\d,]*(?:\.\d{1,2})?)(?!\d|\.\d)""")
    private val account=Regex("""(?:a/?c|acct|account|(?:credit |debit )?card)\s*(?:no\.?|number|ending(?: with| in)?|xx)?[ :#.*x-]*(\d{3,6})(?!\d)""")
    private val reference=Regex("""\b(?:upi\s*(?:ref(?:erence)?|txn|id)|ref(?:erence)?|utr|txn|transaction)\s*(?:no|id|number)?[ .:#/-]*([a-z0-9]{7,32})\b""")
    private val seen=mutableSetOf<String>()
    private val groups=linkedMapOf<String,LongArray>()
    private val identities=mutableMapOf<String,String>()
    private var count=0
    private var skipped=0
    private val total=LongArray(4)
    fun add(body:String){
        if(body.length !in 1..4096)return
        val text=body.lowercase(Locale.ROOT)
        if(excluded.containsMatchIn(text))return
        val bank=patterns.firstOrNull{it.first.containsMatchIn(text)}?.second
        val card=Regex("""credit\s*card|\bcc\b|sbi card""").containsMatchIn(text)
        val upi=Regex("""\bupi\b""").containsMatchIn(text)
        val suffix=account.find(text)?.groupValues?.get(1)
        if(bank==null&&!card&&!upi&&suffix==null)return
        val debit=Regex("""\b(debited|spent|paid|sent|withdrawn|purchased|charged|transferred to)\b""").find(text)
        val credit=Regex("""\b(credited|received|deposited)\b""").find(text)
        if(debit==null&&credit==null)return
        // A beneficiary credit following an outgoing debit is the same transfer.
        if(debit!=null&&credit!=null&&!(debit.range.first<credit.range.first&&upi)){skipped++;return}
        if(card && (credit!=null||Regex("""(?:card|bill)\s+payment|payment (?:of .+ )?towards""").containsMatchIn(text)))return
        val transaction=text.split(Regex("""\b(?:avl|available|avail|balance|bal|limit|outstanding)\b"""),limit=2)[0]
        val match=amount.findAll(transaction).singleOrNull()
        val paise=match?.groupValues?.get(1)?.replace(",","")?.toBigDecimalOrNull()?.movePointRight(2)
        if(paise==null||paise.signum()<=0||paise.precision()>12){skipped++;return}
        val value=paise.longValueExact()
        val ref=reference.find(text)?.groupValues?.get(1)?.takeIf{it.any(Char::isDigit)}
        if(ref!=null&&!seen.add("$ref:$value:${debit!=null}"))return
        val kind=if(card)"credit card" else "account"
        val name=bank?:"Other"
        val group=if(suffix==null)"$name · $kind (unidentified)" else identities.getOrPut("$name:$kind:$suffix"){
            "$name · $kind ${identities.size+1}"
        }
        val byAccount=groups.getOrPut(group){LongArray(4)}
        for(t in listOf(total,byAccount)){
            if(debit!=null){
                t[0]+=value
                if(upi)t[2]+=value
                if(card)t[3]+=value
            }else t[1]+=value
        }
        count++
    }
    fun result():Map<String,Any> = mapOf("total" to total.toList(),"count" to count,"skipped" to skipped,
        "groups" to groups.map{mapOf("name" to it.key,"values" to it.value.toList())})

    companion object {
        fun parseLines(text:String):Map<String,Any>{
            val report=FinanceReport()
            text.lineSequence().forEach{report.add(it)}
            return report.result()
        }
    }
}
