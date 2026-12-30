import type { Metadata } from 'next';
import './globals.css';
import Nav from '@/components/nav';
import Footer from '@/components/footer';
export const metadata: Metadata={title:'Enecom LMS | Learn Anywhere',description:'Enecom Learning Management System'};
export default function RootLayout({children}:{children:React.ReactNode}){return <html lang="en"><body><Nav/><main>{children}</main><Footer/></body></html>}
