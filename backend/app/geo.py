"""Offline GeoIP enrichment (MaxMind GeoLite2-City). Never invents coordinates; non-public IPs are skipped."""
import ipaddress
import logging
from functools import lru_cache

log = logging.getLogger("nids.geo")


class GeoIP:
    def __init__(self, db_path):
        self.reader = None
        try:
            import geoip2.database
            if db_path.exists():
                self.reader = geoip2.database.Reader(str(db_path))
                log.info("GeoIP database loaded: %s", db_path)
            else:
                log.warning("GeoIP database not found at %s - geolocation disabled", db_path)
        except Exception as e:  # missing package or unreadable DB: app keeps working
            log.warning("GeoIP unavailable: %s", e)
        self._lookup = lru_cache(maxsize=20000)(self._lookup_uncached)

    @property
    def available(self) -> bool:
        return self.reader is not None

    def lookup(self, ip: str | None) -> dict | None:
        return self._lookup(ip) if ip else None

    def _lookup_uncached(self, ip: str) -> dict | None:
        if self.reader is None:
            return None
        try:
            addr = ipaddress.ip_address(ip)
        except ValueError:
            return None
        if not addr.is_global:  # private, loopback, link-local, reserved, multicast...
            return None
        try:
            r = self.reader.city(ip)
        except Exception:  # AddressNotFoundError etc.
            return None
        lat, lon = r.location.latitude, r.location.longitude
        if lat is None or lon is None:
            return None
        return {
            "country": r.country.name, "country_iso": r.country.iso_code, "city": r.city.name,
            "location": {"lat": lat, "lon": lon},
        }
