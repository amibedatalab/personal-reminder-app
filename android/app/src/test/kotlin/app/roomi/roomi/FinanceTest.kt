package app.roomi.roomi
import org.junit.Assert.*
import org.junit.Test

class FinanceTest{
 @Test fun totals(){
 val f=FinanceReport()
 val debit="HDFC Bank A/C XX1234 debited Rs. 1,250.50 via UPI Ref 123456789012. Avl Bal Rs. 8,000"
 f.add(debit)
 f.add(debit)
 f.add("HDFC A/C XX5555 credited INR 900.00. UPI ref 992233445566")
 f.add("Rs.850 spent on ICICI credit card ending 9876 at ABC. Available limit Rs.9900")
 f.add("Sent ₹20 from HDFC A/C XX1234 to ABC via UPI")
 val result=f.result()
 assertEquals(3,(result["groups"] as List<*>).size)
 assertEquals(4,result["count"])
 assertEquals(listOf(212050L,90000L,127050L,85000L),result["total"])
 for(word in listOf("1234","5555","9876","ABC","992233445566"))assertFalse(result.toString().contains(word))
 }
 @Test fun exclusions(){
 val f=FinanceReport()
 for(word in listOf("OTP","pending","declined","failed","refund","reversed","payment request","reward","verification","cashback","scheduled")){
 f.add("HDFC UPI debited Rs 20 $word")
 }
 f.add("HDFC Account debited. Avl Bal Rs 1234")
 f.add("ICICI Bank UPI credited INR 500 and debited INR 150")
 f.add("Buy now ₹30 on UPI")
 assertEquals(0,f.result()["count"])
 }
 @Test fun upiCardOverlap(){
 val f=FinanceReport()
 f.add("Rs 50.00 spent via UPI using SBI credit card xx6789")
 assertEquals(listOf(5000L,0L,5000L,5000L),f.result()["total"])
 }
}
