#include <stdio.h>
#include <omp.h>

int main(void)
{
    const long long steps = 5000000000LL;
    const double width = 1.0 / steps;

    double sum = 0.0;
    int threads = 1;

    double start = omp_get_wtime();

    #pragma omp parallel
    {
        #pragma omp single
        threads = omp_get_num_threads();

        #pragma omp for reduction(+:sum) schedule(static)
        for (long long i = 0; i < steps; i++) {
            double x = (i + 0.5) * width;
            sum += 4.0 / (1.0 + x * x);
        }
    }

    double elapsed = omp_get_wtime() - start;

    printf("steps,threads,pi,elapsed_seconds\n");
    printf("%lld,%d,%.15f,%.6f\n",
           steps, threads, sum * width, elapsed);

    return 0;
}
