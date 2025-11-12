# cython: language_level=3
import numpy as np
from math import dist, sin, cos, acos, atan2, degrees, radians

# Weighted calculation function
cpdef calc_wgt(double xg, double yg,
               double[:] xnode,
               double[:] ynode,
               double smoothing):
    """
    Calculate weights based on distance and smoothing factor.
    """
    cdef Py_ssize_t nnodes = xnode.shape[0]
    cdef double alpha = 1 / (smoothing ** 2)

    # Use NumPy for vectorized operations
    Xg = np.ones(nnodes) * xg
    Yg = np.ones(nnodes) * yg
    adistsq = alpha * ((Xg - np.asarray(xnode)) ** 2 + (Yg - np.asarray(ynode)) ** 2)
    wgt = np.exp(-adistsq)

    # Apply mask for distances less than smoothing
    mask = np.ma.masked_less(adistsq, smoothing).mask * np.ones(nnodes)
    wgt = wgt * mask
    return wgt


# Adaptive smoothing function
cpdef calc_nodes_smoothing(double[:] data_x,
                            double[:] data_y,
                            double[:] nodes_x,
                            double[:] nodes_y,
                            double smoothfactor,
                            double maxdist):
    """
    Calculate adaptive smoothing for nodes based on nearest data points.
    """
    cdef Py_ssize_t data_len = data_x.shape[0]
    cdef Py_ssize_t nodes_len = nodes_x.shape[0]
    cdef int i, j
    cdef double xn, yn, xd, yd

    # Allocate arrays
    dists = np.zeros(data_len, dtype=np.double)
    nodes_smoothing = np.zeros(nodes_len, dtype=np.double)

    for i in range(nodes_len):
        xn = nodes_x[i]
        yn = nodes_y[i]
        for j in range(data_len):
            xd = data_x[j]
            yd = data_y[j]
            dists[j] = dist([xn, yn], [xd, yd])
        dists.sort()
        # Use second closest point for smoothing
        nodes_smoothing[i] = dists[1] * smoothfactor
    return nodes_smoothing
