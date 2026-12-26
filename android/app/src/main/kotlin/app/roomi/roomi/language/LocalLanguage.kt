package app.roomi.roomi

import ai.onnxruntime.*
import java.io.Closeable
import java.io.InputStream
import java.text.Normalizer
import java.util.Locale
import kotlin.math.sqrt

// Sentence embeddings only. The only cached vectors describe public category labels.
class LocalLanguage(private val weights:java.nio.ByteBuffer,open:(String)->InputStream):Closeable {
    companion object {
        fun load(assets:android.content.res.AssetManager):LocalLanguage{
            val buffer=assets.openFd("minilm/model.onnx").use{fd->
                fd.createInputStream().use{it.channel.map(java.nio.channels.FileChannel.MapMode.READ_ONLY,fd.startOffset,fd.length)}
            }
            return LocalLanguage(buffer){assets.open("minilm/$it")}
        }
    }
    private data class Piece(val id:Long,val score:Double)
    private val vocab=open("vocab.txt").bufferedReader().useLines { lines ->
        lines.associate { val (word,id,score)=it.split('\t');word to Piece(id.toLong(),score.toDouble()) }
    }
    private val env=OrtEnvironment.getEnvironment()
    private val session=OrtSession.SessionOptions().use { options ->
        options.setIntraOpNumThreads(2)
        options.setInterOpNumThreads(1)
        options.setSessionLogLevel(OrtLoggingLevel.ORT_LOGGING_LEVEL_FATAL)
        env.createSession(weights,options)
    }
    override fun close()=session.close()

    private fun tokens(input:String):LongArray {
        // SentencePiece unigram Viterbi segmentation with the original model IDs.
        val ids=mutableListOf(0L)
        for(token in Normalizer.normalize(input.trim(),Normalizer.Form.NFKC).split(Regex("""\s+"""))){
            val word="▁"+token.take(96)
            val dp=DoubleArray(word.length+1){Double.NEGATIVE_INFINITY}
            dp[0]=0.0
            val back=IntArray(dp.size)
            val pieces=LongArray(dp.size)
            for(i in word.indices){
                for(j in i+1..minOf(word.length,i+32)){
                    val p=vocab[word.substring(i,j)]
                    if(p==null && j>i+1)continue
                    val score=dp[i]+(p?.score?:-100.0)
                    if(score>dp[j]){
                        dp[j]=score;back[j]=i;pieces[j]=p?.id?:3L
                    }
                }
            }
            val path=mutableListOf<Long>()
            var i=word.length
            while(i>0){path.add(pieces[i]);i=back[i]}
            ids.addAll(path.asReversed())
            if(ids.size>=63)break
        }
        return (ids.take(63)+2L).toLongArray()
    }
    private fun embed(text:String):FloatArray {
        val ids=tokens(text)
        fun tensor(a:LongArray)=OnnxTensor.createTensor(env,arrayOf(a))
        tensor(ids).use { input ->
            tensor(LongArray(ids.size){1L}).use { mask ->
                tensor(LongArray(ids.size)).use { types ->
                    session.run(mapOf("input_ids" to input,"attention_mask" to mask,"token_type_ids" to types)
                        .filterKeys{it in session.inputNames}).use { result ->
                        val data=(result[0] as OnnxTensor).floatBuffer
                        val vector=FloatArray(data.remaining()/ids.size)
                        repeat(ids.size){for(i in vector.indices)vector[i]+=data.get()}
                        val norm=sqrt(vector.sumOf{it.toDouble()*it}).toFloat().coerceAtLeast(1e-9f)
                        return FloatArray(vector.size){vector[it]/norm}
                    }
                }
            }
        }
    }
    private val examples by lazy {mapOf(
        "Delivery" to "Your parcel is expected to arrive at your doorstep soon",
        "Pickup" to "Your order is ready for collection or pickup",
        "Appointment" to "Upcoming doctor visit, examination or scheduled appointment",
        "Meeting" to "You are invited to attend a call or meeting",
        "Due date" to "Last day to submit your application before the deadline",
        "Payment" to "Your next bill or installment payment is due",
        "Renewal" to "Your subscription or membership expires or renews soon",
        "Exam" to "Upcoming exam schedule and test date for students",
        "Travel" to "Your journey departs on this travel date",
        "Event" to "You are invited to an upcoming event or activity",
        "Past" to "Order placed, submitted or paid. Receipt issued on purchase date",
        "Ignore" to "Advertisement special offer sale discount coupon valid until"
    ).mapValues{embed(it.value)} }
    private val regional by lazy {mapOf(
        "Renewal" to "आपकी सदस्यता समाप्त होने वाली है",
        "Delivery" to "आपका पार्सल इस दिन पहुंचेगा",
        "Due date" to "आवेदन जमा करने की अंतिम तिथि",
        "Exam" to "परीक्षा की तारीख",
        "Payment" to "बिल भरने की आखिरी तारीख",
        "Meeting" to "बैठक का समय",
        "Past" to "भुगतान हो गया है",
        "Ignore" to "ऑफर और छूट"
    ).mapValues{embed(it.value)} }
    private val roman by lazy {mapOf(
        "Delivery" to "aapka parcel ghar aa jayega",
        "Renewal" to "aapki membership khatam ho rahi hai",
        "Exam" to "exam ki tarikh",
        "Payment" to "bill bharne ki last date",
        "Due date" to "form jama karne ki aakhri tareekh",
        "Past" to "payment ho gaya hai"
    ).mapValues{embed(it.value)} }
    private val commands by lazy {
        mapOf(
            "brief" to listOf("What is on my schedule today","आज मेरे कौन से काम बाकी हैं","aaj mere kya plans hain","aaj ka agenda sunao"),
            "todo" to listOf("Put groceries on my task list","मेरी सूची में दूध लिख लो","meri list mein doodh daal do","todo mein report add karo"),
            "reminder" to listOf("Remind me to call tomorrow","मुझे दवा लेना याद दिलाना","kal mujhe phone karna yaad dilana","alarm laga do")
        ).mapValues{(_,phrases)->phrases.map{embed(it)}}
    }
    fun intent(text:String):String {
        if(text.isBlank())return "unknown"
        val v=embed(text.take(512).lowercase(Locale.ROOT))
        val ranked=commands.mapValues{(_,group)->group.maxOf{x->v.indices.sumOf{v[it].toDouble()*x[it]}}}
            .entries.sortedByDescending{it.value}
        return if(ranked[0].value>=0.39 && ranked[0].value-ranked[1].value>=0.05)ranked.first().key else "unknown"
    }
    fun score(text:String):Pair<String,Double>{
        val v=embed(text)
        val scores=examples.mapValues{(_,x)->v.indices.sumOf{v[it].toDouble()*x[it]}}
        val extra=if(text.any{it in '\u0900'..'\u097f'})regional else roman
        val best=(scores.entries+extra.mapValues{(_,x)->v.indices.sumOf{v[it].toDouble()*x[it]}}.entries).maxBy{it.value}
        return best.key to best.value
    }
}
