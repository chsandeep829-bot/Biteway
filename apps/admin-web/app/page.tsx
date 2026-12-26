const areas = ['Customers','Restaurants','Delivery partners','Orders','Payments & refunds','Service areas'];
export default function AdminHome() {
  return <main style={{minHeight:'100vh',background:'#101010',color:'#f7f4ef',fontFamily:'Arial,sans-serif',padding:'40px 6vw'}}>
    <p style={{color:'#ff6b35',letterSpacing:3,fontWeight:800}}>BITEWAY CONTROL</p><h1 style={{fontSize:48}}>Platform overview</h1>
    <p style={{color:'#aaa'}}>Operations workspace foundation. Access control and live metrics must be connected before production use.</p>
    <div style={{display:'grid',gridTemplateColumns:'repeat(auto-fit,minmax(210px,1fr))',gap:14,marginTop:30}}>
      {areas.map((area)=><section key={area} style={{background:'#1b1b1b',border:'1px solid #333',borderRadius:16,padding:22}}><h2 style={{fontSize:19}}>{area}</h2><p style={{color:'#999',fontSize:14}}>Module planned</p></section>)}
    </div>
  </main>;
}
