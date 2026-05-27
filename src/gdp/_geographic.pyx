# cython: language_level=3
from math import sin, cos, atan2, radians, degrees, sqrt

# -----------------------------
# Point Class
# -----------------------------
cdef class Point:
    cdef double _lon
    cdef double _lat

    def __init__(self, double lon, double lat):
        self._lon = lon
        self._lat = lat

    @property
    def lon(self):
        return self._lon

    @property
    def lat(self):
        return self._lat


# -----------------------------
# Line Class
# -----------------------------
cdef class Line:
    cdef Point point1
    cdef Point point2

    def __init__(self, Point point1, Point point2):
        self.point1 = point1
        self.point2 = point2

    cpdef double calc_gcarc(self):
        """
        Calculate great-circle arc between two points (degrees).
        """
        cdef double lon1 = radians(self.point1._lon)
        cdef double lat1 = radians(self.point1._lat)
        cdef double lon2 = radians(self.point2._lon)
        cdef double lat2 = radians(self.point2._lat)
        cdef double delta_lon = lon2 - lon1
        cdef double delta_lat = lat2 - lat1
        cdef double a = (sin(delta_lat / 2))**2 + cos(lat1) * cos(lat2) * (sin(delta_lon / 2))**2
        cdef double gcarc = 2 * atan2(sqrt(a), sqrt(1 - a))
        return degrees(gcarc)

    cpdef double calc_dist(self):
        """
        Calculate distance between two points using adaptive Earth radius.
        """
        cdef double mid_lat = radians((self.point1._lat + self.point2._lat) / 2)
        cdef double r1 = 6378.0  # Equatorial radius (km)
        cdef double r2 = 6356.0  # Polar radius (km)
        cdef double a1 = r1**2 * cos(mid_lat)
        cdef double a2 = r2**2 * sin(mid_lat)
        cdef double b1 = r1 * cos(mid_lat)
        cdef double b2 = r2 * sin(mid_lat)
        cdef double earth_radius = sqrt((a1**2 + a2**2) / (b1**2 + b2**2))
        return earth_radius * radians(self.calc_gcarc())

    cpdef double calc_az(self):
        """
        Calculate azimuth from point1 to point2 (degrees).
        """
        cdef double lon1 = radians(self.point1._lon)
        cdef double lat1 = radians(self.point1._lat)
        cdef double lon2 = radians(self.point2._lon)
        cdef double lat2 = radians(self.point2._lat)
        cdef double delta_lon = lon2 - lon1
        cdef double az = atan2(sin(delta_lon) * cos(lat2),
                               cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(delta_lon))
        az = degrees(az)
        if az < 0:
            az += 360
        return az

    cpdef double calc_baz(self):
        """
        Calculate back-azimuth from point2 to point1 (degrees).
        """
        cdef double lon1 = radians(self.point2._lon)
        cdef double lat1 = radians(self.point2._lat)
        cdef double lon2 = radians(self.point1._lon)
        cdef double lat2 = radians(self.point1._lat)
        cdef double delta_lon = lon2 - lon1
        cdef double baz = atan2(sin(delta_lon) * cos(lat2),
                                cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(delta_lon))
        baz = degrees(baz)
        if baz < 0:
            baz += 360
        return baz

    cpdef bint is_intersect_line(self, Line line):
        """
        Check if two lines intersect (simple CCW test).
        """
        cdef Point point3 = line.point1
        cdef Point point4 = line.point2
        cdef bint ccw_123 = ((point3._lat - self.point1._lat) * (self.point2._lon - self.point1._lon) >
                             (self.point2._lat - self.point1._lat) * (point3._lon - self.point1._lon))
        cdef bint ccw_124 = ((point4._lat - self.point1._lat) * (self.point2._lon - self.point1._lon) >
                             (self.point2._lat - self.point1._lat) * (point4._lon - self.point1._lon))
        cdef bint ccw_134 = ((point4._lat - self.point1._lat) * (point3._lon - self.point1._lon) >
                             (point3._lat - self.point1._lat) * (point4._lon - self.point1._lon))
        cdef bint ccw_234 = ((point4._lat - self.point2._lat) * (point3._lon - self.point2._lon) >
                             (point3._lat - self.point2._lat) * (point4._lon - self.point2._lon))
        return ccw_134 != ccw_234 and ccw_123 != ccw_124


# -----------------------------
# Polygon Class
# -----------------------------
cdef class Polygon:
    cdef list lon
    cdef list lat

    def __init__(self, list polygon_lon, list polygon_lat):
        self.lon = polygon_lon
        self.lat = polygon_lat
        if polygon_lon[0] != polygon_lon[-1] or polygon_lat[0] != polygon_lat[-1]:
            raise ValueError("Polygon must be closed: first and last points must match.")

    cpdef list get_lines(self):
        """
        Return list of Line objects representing polygon edges.
        """
        cdef int i
        cdef int nlines = len(self.lon) - 1
        cdef list lines = []
        for i in range(nlines):
            lines.append(Line(Point(self.lon[i], self.lat[i]),
                              Point(self.lon[i + 1], self.lat[i + 1])))
        return lines

    cpdef bint is_point_in(self, Point point, bint inverse=False):
        """
        Ray casting algorithm to check if point is inside polygon.
        """
        cdef list lon_range = [min(self.lon), max(self.lon)]
        cdef list lat_range = [min(self.lat), max(self.lat)]
        cdef double dlon, dlat
        cdef int num_intersects = 0

        if point._lon < lon_range[0] or point._lon > lon_range[1] or point._lat < lat_range[0] or point._lat > lat_range[1]:
            return inverse

        dlon = (lon_range[1] - lon_range[0]) / 10
        dlat = (lat_range[1] - lat_range[0]) / 10
        cdef list test_lines = [
            Line(point, Point(point._lon, lat_range[1] + dlat)),
            Line(point, Point(point._lon, lat_range[0] - dlat)),
            Line(point, Point(lon_range[1] + dlon, point._lat)),
            Line(point, Point(lon_range[0] - dlon, point._lat))
        ]

        for test_line in test_lines:
            num_intersects = 0
            for line in self.get_lines():
                if line.is_intersect_line(test_line):
                    num_intersects += 1
            if num_intersects:
                break

        return (num_intersects % 2 == 1) ^ inverse


# -----------------------------
# Earth Radius Function
# -----------------------------
cpdef double calc_earth_radius(double lat):
    """
    Calculate Earth radius at given latitude using WGS84 approximation.
    """
    cdef double r1 = 6378.0  # Equatorial radius
    cdef double r2 = 6356.0  # Polar radius
    cdef double a1 = r1**2 * cos(lat)
    cdef double a2 = r2**2 * sin(lat)
    cdef double b1 = r1 * cos(lat)
    cdef double b2 = r2 * sin(lat)
    return sqrt((a1**2 + a2**2) / (b1**2 + b2**2))
