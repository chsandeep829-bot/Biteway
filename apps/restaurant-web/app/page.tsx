"use client";
import { useEffect, useState, FormEvent } from 'react';
import { initializeApp, getApps } from 'firebase/app';
import { getAuth, onAuthStateChanged, signInWithEmailAndPassword, createUserWithEmailAndPassword, GoogleAuthProvider, signInWithPopup, signOut, User } from 'firebase/auth';

const firebaseApp = getApps().length ? getApps()[0] : initializeApp({apiKey:"AIzaSyCtkO64XulVwFHZpJvhFV2j3yI-mvufkU",authDomain:"sandeep-auth-517912.firebaseapp.com",projectId:"sandeep-auth-517912",appId:"1:517912:web:biteway"});
const auth = getAuth(firebaseApp);
const api = async (path:string, token:string, method="GET", body?:unknown) => {
  const r=await fetch('/api/v1/ops'+path,{method,headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:body?JSON.stringify(body):undefined});
  const data=await r.json(); if(!r.ok) throw new Error(data.error||'Request failed'); return data;
};
const field={width:'100%',padding:13,borderRadius:10,border:'1px solid #393939',background:'#151515',color:'#fff',margin:'6px 0 14px'};
const button={padding:'12px 18px',borderRadius:10,border:0,background:'#ff6b35',color:'#151515',fontWeight:800,cursor:'pointer' as const};
export default function RestaurantHome(){
 const [user,setUser]=useState<User|null>(null),[email,setEmail]=useState(''),[password,setPassword]=useState(''),[message,setMessage]=useState(''),[busy,setBusy]=useState(false),[token,setToken]=useState('');
 const [restaurants,setRestaurants]=useState<any[]>([]),[restaurantId,setRestaurantId]=useState(''),[orders,setOrders]=useState<any[]>([]);
 const [application,setApplication]=useState({name:'',phone:'',description:'',fssaiNumber:'',addressLine:'',city:'',state:'Andhra Pradesh',postalCode:'',cuisineTypes:'Indian'});
 const [category,setCategory]=useState('Main course'),[item,setItem]=useState({name:'',description:'',price:'',categoryId:''});
 async function refresh(t:string){try{const d=await api('/restaurants/mine',t);setRestaurants(d.items||[]);const approved=(d.items||[]).find((x:any)=>x.status==='approved');if(approved){setRestaurantId(approved.id);const o=await api('/restaurants/'+approved.id+'/orders',t);setOrders(o.items||[]);}}catch(e:any){setMessage(e.message);}}
 useEffect(()=>onAuthStateChanged(auth,async u=>{setUser(u);if(u){const t=await u.getIdToken();setToken(t);await api('/me',t).catch(()=>{});await refresh(t);}}),[]);
 async function submit(e:FormEvent){e.preventDefault();setBusy(true);setMessage('');try{await (password.length>=6?signInWithEmailAndPassword(auth,email,password):Promise.reject(new Error('Password must contain at least 6 characters.'))); }catch(err:any){setMessage(err.message);}finally{setBusy(false);}}
 async function register(){setBusy(true);try{await createUserWithEmailAndPassword(auth,email,password);setMessage('Account created. Verify your email in Firebase, then sign in.');}catch(e:any){setMessage(e.message);}finally{setBusy(false);}}
 async function run(fn:()=>Promise<any>){setBusy(true);setMessage('');try{await fn();setMessage('Saved successfully.');await refresh(token);}catch(e:any){setMessage(e.message);}finally{setBusy(false);}}
 const input=(label:string,value:string,onChange:(v:string)=>void,type='text')=><label style={{display:'block',color:'#bbb',fontSize:13}}>{label}<input required value={value} type={type} onChange={e=>onChange(e.target.value)} style={field}/></label>;
 return <main style={{minHeight:'100vh',background:'#101010',color:'#f7f4ef',fontFamily:'Arial,sans-serif',padding:'32px 6vw'}}>
  <header style={{display:'flex',justifyContent:'space-between',alignItems:'center',maxWidth:1100,margin:'auto'}}><b style={{color:'#ff6b35',letterSpacing:3}}>BITEWAY PARTNER</b>{user&&<button style={button} onClick={()=>signOut(auth)}>Sign out</button>}</header>
  <section style={{maxWidth:1100,margin:'48px auto'}}><p style={{color:'#ff6b35',fontWeight:800}}>RESTAURANT WORKSPACE</p><h1 style={{fontSize:'clamp(34px,6vw,58px)',margin:'10px 0'}}>Your kitchen. Your business.</h1><p style={{color:'#aaa'}}>Apply to join Biteway, manage your menu and process incoming orders.</p>
  {message&&<p style={{background:'#292019',padding:14,borderRadius:10}}>{message}</p>}
  {!user?<section style={{maxWidth:440,background:'#1b1b1b',padding:24,borderRadius:18,marginTop:28}}><h2>Partner sign in</h2><form onSubmit={submit}>{input('Email',email,setEmail,'email')}{input('Password',password,setPassword,'password')}<button style={button} disabled={busy}>Sign in</button></form><p><button style={{...button,background:'#eee'}} onClick={()=>signInWithPopup(auth,new GoogleAuthProvider())}>Continue with Google</button></p><button onClick={register} style={{background:'none',border:0,color:'#ff9a70',cursor:'pointer'}}>Create partner account</button></section>:
  <><section style={{display:'grid',gridTemplateColumns:'repeat(auto-fit,minmax(280px,1fr))',gap:18,marginTop:28}}>
   <article style={{background:'#1b1b1b',padding:22,borderRadius:16}}><h2>Restaurant application</h2>{restaurants.length>0&&restaurants.map(r=><p key={r.id}>{r.name} — <b style={{color:'#ff9a70'}}>{r.status}</b></p>)}<form onSubmit={e=>{e.preventDefault();void run(()=>api('/restaurants/apply',token,'POST',{...application,cuisineTypes:application.cuisineTypes.split(',').map(x=>x.trim())}));}}>{Object.entries(application).map(([k,v])=><label key={k} style={{display:'block',color:'#bbb',fontSize:13}}>{k.replace(/[A-Z]/g,' $&')}<input required value={v} onChange={e=>setApplication(s=>({...s,[k]:e.target.value}))} style={field}/></label>)}<button style={button} disabled={busy}>Submit for approval</button></form></article>
   {restaurantId&&<article style={{background:'#1b1b1b',padding:22,borderRadius:16}}><h2>Menu management</h2><form onSubmit={e=>{e.preventDefault();void run(()=>api('/restaurants/'+restaurantId+'/menu/categories',token,'POST',{name:category}));}}><label>New category<input style={field} value={category} onChange={e=>setCategory(e.target.value)}/></label><button style={button}>Add category</button></form><hr style={{borderColor:'#333',margin:'24px 0'}}/><form onSubmit={e=>{e.preventDefault();void run(()=>api('/restaurants/'+restaurantId+'/menu/items',token,'POST',{name:item.name,description:item.description,pricePaise:Math.round(Number(item.price)*100),categoryId:item.categoryId||undefined}));}}><h3>Add menu item</h3>{input('Item name',item.name,v=>setItem(s=>({...s,name:v})))}{input('Description',item.description,v=>setItem(s=>({...s,description:v})))}{input('Price (₹)',item.price,v=>setItem(s=>({...s,price:v})),'number')}{input('Category ID (optional)',item.categoryId,v=>setItem(s=>({...s,categoryId:v})))}<button style={button}>Add item</button></form></article>}
  </section>
  {restaurantId&&<section style={{marginTop:24,background:'#1b1b1b',padding:22,borderRadius:16}}><h2>Incoming orders</h2>{orders.length?orders.map(o=><div key={o.id} style={{padding:14,borderBottom:'1px solid #333'}}><b>#{o.orderNumber}</b> · ₹{(o.totalPaise/100).toFixed(2)} · {o.status}<div style={{display:'flex',gap:8,flexWrap:'wrap',marginTop:10}}>{['accepted','preparing','ready_for_pickup'].map(s=><button key={s} style={button} onClick={()=>void run(()=>api('/restaurants/'+restaurantId+'/orders/'+o.id+'/status',token,'POST',{status:s}))}>{s.replaceAll('_',' ')}</button>)}</div></div>):<p style={{color:'#aaa'}}>No orders yet.</p>}</section>}
  </>}
  </section></main>;
}
