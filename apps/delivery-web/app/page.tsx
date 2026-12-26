export default function DeliveryHome() {
  const tasks = ["Go online when you are ready to accept deliveries", "View pickup and drop-off details", "Update pickup and delivery status", "Track completed deliveries and earnings"];
  return <main style={{ minHeight: "100vh", background: "#101010", color: "#f7f4ef", fontFamily: "Arial,sans-serif", padding: "48px 7vw" }}>
    <p style={{ color: "#ff6b35", letterSpacing: 3, fontWeight: 800 }}>BITEWAY DELIVERY</p>
    <h1 style={{ fontSize: "clamp(36px,7vw,68px)", maxWidth: 720, lineHeight: 1.04 }}>Deliver more.<br/><span style={{ color: "#ff6b35" }}>Earn on your schedule.</span></h1>
    <p style={{ color: "#aaa", maxWidth: 560, lineHeight: 1.7 }}>Your delivery partner workspace. Partner verification, live dispatch and earnings tools are being connected.</p>
    <section style={{ marginTop: 36, padding: 24, border: "1px solid #333", borderRadius: 18, maxWidth: 620, background: "#191919" }}>
      <h2>Delivery workspace</h2><p style={{ color: "#aaa" }}>This portal is a starter screen and does not yet accept or assign live deliveries.</p>
      <ul style={{ color: "#ddd", lineHeight: 2 }}>{tasks.map((task) => <li key={task}>{task}</li>)}</ul>
    </section>
  </main>;
}
