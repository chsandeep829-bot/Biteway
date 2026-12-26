export default function RestaurantHome() {
  return <main style={{minHeight:'100vh',background:'#101010',color:'#f7f4ef',fontFamily:'Arial,sans-serif',padding:'48px 7vw'}}>
    <p style={{color:'#ff6b35',letterSpacing:3,fontWeight:800}}>BITEWAY PARTNER</p>
    <h1 style={{fontSize:'clamp(36px,7vw,68px)',maxWidth:720,lineHeight:1.04}}>Your kitchen.<br/><span style={{color:'#ff6b35'}}>More ways to grow.</span></h1>
    <p style={{color:'#aaa',maxWidth:560,lineHeight:1.7}}>Manage your restaurant profile, menu and incoming orders from one place. Partner onboarding and live order tools are being built.</p>
    <section style={{marginTop:36,padding:24,border:'1px solid #333',borderRadius:18,maxWidth:620,background:'#191919'}}>
      <h2>Partner workspace</h2><p style={{color:'#aaa'}}>This starter portal is not connected to live orders yet.</p>
      <ul style={{color:'#ddd',lineHeight:2}}><li>Restaurant registration and verification</li><li>Menu and availability management</li><li>Order acceptance and preparation updates</li><li>Sales and payout reports</li></ul>
    </section>
  </main>;
}
