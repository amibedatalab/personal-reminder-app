package app.roomi.roomi

import android.content.ContentResolver
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions

// Product names are suggestions until approved. Source pixels and raw OCR are discarded.
class TicketReader(private val resolver:ContentResolver,private val assets:android.content.res.AssetManager) {
    fun read(uri:Uri,pdf:Boolean):Set<Booking>{
        require(uri.scheme=="content")
        return scan(uri,pdf,null)
    }
    internal fun scan(uri:Uri?,pdf:Boolean,bitmap:Bitmap?):Set<Booking>{
        val found=linkedSetOf<Booking>()
        val model=TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        val language=lazy { LocalLanguage.load(assets) }
        val hindi=lazy { TextRecognition.getClient(com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions.Builder().build()) }
        fun recognize(image:Bitmap){
            try{
                val frame=InputImage.fromBitmap(image,0)
                val regional=runCatching{Tasks.await(hindi.value.process(frame))}.getOrNull()
                val devanagari=regional?.text.orEmpty()
                val scan=if(regional!=null && devanagari.count{it in '\u0900'..'\u097f'}>=3)regional else Tasks.await(model.process(frame))
                val text=scan.text
                val cells=mutableListOf<Cell>()
                for(block in scan.textBlocks)for(line in block.lines){
                    val box=line.boundingBox?:continue
                    val height=box.height().coerceAtLeast(1)
                    var left=box.left
                    var end=left
                    val parts=mutableListOf<String>()
                    fun flush(){
                        if(parts.isNotEmpty())cells.add(Cell(parts.joinToString(" ").trim(),left,box.centerY(),height))
                        parts.clear()
                    }
                    for(element in line.elements){
                        val bounds=element.boundingBox?:continue
                        if(bounds.left-end>2*height)flush()
                        if(parts.isEmpty())left=bounds.left
                        parts.add(element.text)
                        end=bounds.right
                    }
                    flush()
                }
                val subscriptions=SubscriptionRows.extract(cells)
                if(subscriptions!=null){
                    found.addAll(subscriptions)
                    return
                }
                val booking=try{ Booking.understand(text){language.value} }
                    catch(_:Exception){Booking.fromTicket(text)}
                    catch(_:LinkageError){Booking.fromTicket(text)}
                booking?.let(found::add)
            }finally{image.recycle()}
        }
        try{
            if(bitmap!=null) recognize(bitmap)
            else if(pdf){
                val descriptor=requireNotNull(resolver.openFileDescriptor(requireNotNull(uri),"r"))
                descriptor.use {
                    PdfRenderer(it).use { doc->
                        require(doc.pageCount in 1..20)
                        for(i in 0 until doc.pageCount){
                            if(Thread.currentThread().isInterrupted)break
                            doc.openPage(i).use { page->
                                val scale=2400.0/maxOf(page.width,page.height)
                                val bitmap=Bitmap.createBitmap((page.width*scale).toInt(),(page.height*scale).toInt(),Bitmap.Config.ARGB_8888)
                                bitmap.eraseColor(Color.WHITE)
                                page.render(bitmap,null,null,PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                recognize(bitmap)
                            }
                        }
                    }
                }
            }else{
                val options=BitmapFactory.Options().apply{inJustDecodeBounds=true}
                resolver.openInputStream(requireNotNull(uri))?.use{BitmapFactory.decodeStream(it,null,options)}
                require(options.outWidth>0 && options.outHeight>0)
                options.inJustDecodeBounds=false
                while(maxOf(options.outWidth,options.outHeight)/options.inSampleSize.coerceAtLeast(1)>3200){
                    options.inSampleSize=options.inSampleSize.coerceAtLeast(1)*2
                }
                val image=resolver.openInputStream(requireNotNull(uri))?.use{BitmapFactory.decodeStream(it,null,options)}
                recognize(requireNotNull(image))
            }
            return found
        }finally{model.close();if(hindi.isInitialized())hindi.value.close();if(language.isInitialized())language.value.close()}
    }
}
