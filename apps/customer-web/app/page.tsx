const categories = ['Biryani', 'Pizza', 'Burgers', 'South Indian', 'Desserts', 'Healthy'];

export default function HomePage() {
  return (
    <main className="shell">
      <nav className="nav">
        <a className="brand" href="#home">BITEWAY<span>.</span></a>
        <div className="navActions"><button className="location">⌖ <span>Choose delivery location</span></button><button className="login">Sign in</button></div>
      </nav>
      <section className="hero" id="home">
        <p className="eyebrow">GOOD FOOD. GOOD MOOD.</p>
        <h1>Your next favourite<br /><span>meal is closer.</span></h1>
        <p className="sub">Discover restaurants and dishes around your delivery location.</p>
        <div className="search"><span>⌕</span><input aria-label="Search" placeholder="Search restaurants or dishes" /><button>Search</button></div>
      </section>
      <section className="section">
        <div className="sectionHead"><div><p className="eyebrow">FIND YOUR CRAVING</p><h2>Explore categories</h2></div></div>
        <div className="categories">{categories.map((item, i) => <div className="category" key={item}><div className="categoryIcon">{['🍛','🍕','🍔','🥘','🍰','🥗'][i]}</div><strong>{item}</strong></div>)}</div>
      </section>
      <section className="emptyState"><div className="emptyIcon">✦</div><h2>Good things are cooking.</h2><p>Restaurant listings will appear here when Biteway is connected to live restaurant and service-zone data.</p></section>
      <footer>© {new Date().getFullYear()} Biteway. Your food. Your way.</footer>
    </main>
  );
}
