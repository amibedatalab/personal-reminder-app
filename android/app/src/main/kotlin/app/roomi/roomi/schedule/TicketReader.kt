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

// Only fixed categories and timestamps cross back to the UI.
class TicketReader(private val resolver:ContentResolver,private val assets:android.content.res.AssetManager) {
    fun read(uri:Uri,pdf:Boolean):Set<Booking>{
        require(uri.scheme=="content")
        val found=linkedSetOf<Booking>()
        val model=TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        val language=lazy { LocalLanguage.load(assets) }
        val hindi=lazy { TextRecognition.getClient(com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions.Builder().build()) }
        fun recognize(image:Bitmap){
            try{
                val frame=InputImage.fromBitmap(image,0)
                val devanagari=runCatching{Tasks.await(hindi.value.process(frame)).text}.getOrDefault("")
                val text=if(devanagari.count{it in '\u0900'..'\u097f'}>=3)devanagari else Tasks.await(model.process(frame)).text
                val booking=try{ Booking.understand(text){language.value} }
                    catch(_:Exception){Booking.fromTicket(text)}
                    catch(_:LinkageError){Booking.fromTicket(text)}
                booking?.let(found::add)
            }finally{image.recycle()}
        }
        try{
            if(pdf){
                val descriptor=requireNotNull(resolver.openFileDescriptor(uri,"r"))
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
                resolver.openInputStream(uri)?.use{BitmapFactory.decodeStream(it,null,options)}
                require(options.outWidth>0 && options.outHeight>0)
                options.inJustDecodeBounds=false
                while(maxOf(options.outWidth,options.outHeight)/options.inSampleSize.coerceAtLeast(1)>3200){
                    options.inSampleSize=options.inSampleSize.coerceAtLeast(1)*2
                }
                val image=resolver.openInputStream(uri)?.use{BitmapFactory.decodeStream(it,null,options)}
                recognize(requireNotNull(image))
            }
            return found
        }finally{model.close();if(hindi.isInitialized())hindi.value.close();if(language.isInitialized())language.value.close()}
    }
}
