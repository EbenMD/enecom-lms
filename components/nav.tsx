'use client';
import Link from 'next/link';
import { useEffect, useState } from 'react';
import { supabase } from '@/lib/supabase';
import { BookOpen, GraduationCap, Headphones, Info, LogIn, Menu, UserPlus, X } from 'lucide-react';
export default function Nav(){
 const [user,setUser]=useState<any>(null),[open,setOpen]=useState(false);
 useEffect(()=>{if(!supabase)return;supabase.auth.getUser().then(({data})=>setUser(data.user));const {data:{subscription}}=supabase.auth.onAuthStateChange((_e,s)=>setUser(s?.user??null));return()=>subscription.unsubscribe()},[]);
 const links=<><Link href="/" onClick={()=>setOpen(false)}><span className="navico"><GraduationCap size={18}/></span>Home</Link><Link href="/courses" onClick={()=>setOpen(false)}><BookOpen size={18}/>Courses</Link><a href="#about" onClick={()=>setOpen(false)}><Info size={18}/>About</a><a href="#contact" onClick={()=>setOpen(false)}><Headphones size={18}/>Support</a></>;
 return <><div className="topbar"><span>☎　🟢 0500111663 / 0245867221</span><span>▣ MoMo: 0242288811</span><span>◎ ebenmd.github.io/enecomweb/</span></div><header className="header"><Link href="/" className="brand"><img src="/logo.webp" alt="Enecom IT Solutions GH"/></Link><nav className="desktopnav">{links}</nav><div className="navactions">{user?<><Link className="outlinebtn" href="/dashboard">My Dashboard</Link><button className="solidbtn" onClick={async()=>{await supabase?.auth.signOut();location.href='/'}}>Logout</button></>:<><Link className="outlinebtn" href="/register"><UserPlus size={17}/> Register</Link><Link className="solidbtn" href="/login"><LogIn size={17}/> Login</Link></>}</div><button className="menubtn" onClick={()=>setOpen(!open)} aria-label="Toggle menu">{open?<X/>:<Menu/>}</button></header>{open&&<div className="mobilemenu">{links}{!user&&<><Link href="/register">Register</Link><Link href="/login">Login</Link></>}</div>}</>
}
