"use client";

import { FormEvent, useEffect, useState } from 'react';

type Restaurant = {
  id: string;
  name: string;
  slug: string;
  description: string | null;
  cuisineTypes: string[];
  city: string;
  state: string;
  postalCode: string;
};

const categories = ['Biryani', 'Pizza', 'Burgers', 'South Indian', 'Desserts', 'Healthy'];
const categoryIcons = ['🍛', '🍕', '🍔', '🥘', '🍰', '🥗'];

export default function HomePage() {
  const [query, setQuery] = useState('');
  const [location, setLocation] = useState('');
  const [restaurants, setRestaurants] = useState<Restaurant[]>([]);
  const [loading, setLoading] = useState(true);
  const [searched, setSearched] = useState(false);
  const [error, setError] = useState('');

  async function loadRestaurants(search = query, place = location) {
    setLoading(true);
    setError('');
    const params = new URLSearchParams();
    if (search.trim()) params.set('q', search.trim());
    if (/^\\d{6}$/.test(place.trim())) params.set('postalCode', place.trim());
    else if (place.trim()) params.set('city', place.trim());
    params.set('limit', '30');
    try {
      const response = await fetch('/api/v1/restaurants?' + params.toString(), { cache: 'no-store' });
      if (!response.ok) throw new Error('Restaurant service is temporarily unavailable.');
      const data = await response.json();
      setRestaurants(Array.isArray(data.items) ? data.items : []);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not load restaurants.');
      setRestaurants([]);
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    void loadRestaurants('', '');
  }, []);

  function handleSearch(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setSearched(true);
    void loadRestaurants(query, location);
  }

  return (
    <main className="shell">
      <nav className="nav">
        <a className="brand" href="#home">BITEWAY<span>.</span></a>
        <div className="navActions"><span className="locationLabel">Delivering across your area</span><button className="login" type="button">Sign in</button></div>
      </nav>
      <section className="hero" id="home">
        <p className="eyebrow">GOOD FOOD. GOOD MOOD.</p>
        <h1>Your next favourite<br /><span>meal is closer.</span></h1>
        <p className="sub">Discover restaurants and dishes around your delivery location.</p>
        <form className="search" onSubmit={handleSearch}>
          <span aria-hidden="true">⌕</span>
          <input aria-label="Search restaurants or dishes" value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Search restaurants or dishes" />
          <input className="locationInput" aria-label="City or PIN code" value={location} onChange={(event) => setLocation(event.target.value)} placeholder="City / PIN code" />
          <button type="submit">Search</button>
        </form>
      </section>
      <section className="section">
        <div className="sectionHead"><div><p className="eyebrow">FIND YOUR CRAVING</p><h2>Explore categories</h2></div></div>
        <div className="categories">{categories.map((item, i) => <div className="category" key={item}><div className="categoryIcon">{categoryIcons[i]}</div><strong>{item}</strong></div>)}</div>
      </section>
      <section className="restaurantsSection">
        <div className="sectionHead"><div><p className="eyebrow">FRESH FROM YOUR NEIGHBOURHOOD</p><h2>Restaurants near you</h2></div><span className="resultCount">{restaurants.length} found</span></div>
        {loading ? <div className="statusState">Finding restaurants…</div> : error ? <div className="statusState errorState">{error}<button type="button" onClick={() => void loadRestaurants()}>Try again</button></div> : restaurants.length ? (
          <div className="restaurantGrid">{restaurants.map((restaurant) => (
            <article className="restaurantCard" key={restaurant.id}>
              <div className="restaurantArt"><span>✦</span><small>BITEWAY</small></div>
              <div className="restaurantInfo">
                <div className="restaurantTitle"><h3>{restaurant.name}</h3><span className="openDot">●</span></div>
                <p>{restaurant.description || (restaurant.cuisineTypes || []).join(' · ') || 'Restaurant'}</p>
                <div className="restaurantMeta"><span>{(restaurant.cuisineTypes || []).slice(0, 3).join(' · ') || 'Local favourites'}</span><span>{restaurant.city}</span></div>
              </div>
            </article>
          ))}</div>
        ) : <div className="emptyState"><div className="emptyIcon">✦</div><h2>{searched ? 'No matching restaurants yet.' : 'Good things are cooking.'}</h2><p>{searched ? 'Try another restaurant name, cuisine, city or PIN code.' : 'Approved restaurants will appear here as they join Biteway.'}</p></div>}
      </section>
      <footer>© {new Date().getFullYear()} Biteway. Your food. Your way.</footer>
    </main>
  );
}
