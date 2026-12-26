/** @type {import('next').NextConfig} */
const nextConfig = {
  async rewrites() {
    return [
      {
        source: "/api/:path*",
        destination: "https://biteway-api.fancy-sunset-3893.workers.dev/api/:path*",
      },
    ];
  },
};

module.exports = nextConfig;
