package main

import (
    "fmt"
    "os"
    "time"

    corev1 "k8s.io/api/core/v1"
    "k8s.io/client-go/informers"
    "k8s.io/client-go/kubernetes"
    "k8s.io/client-go/rest"
    "k8s.io/client-go/tools/cache"
)

func main() {
    // Create in-cluster config
    config, err := rest.InClusterConfig()
    if err != nil {
        panic(err.Error())
    }

    // Create clientset
    clientset, err := kubernetes.NewForConfig(config)
    if err != nil {
        panic(err.Error())
    }

    // Get namespace from environment variable (injected by K8s)
    namespace := os.Getenv("POD_NAMESPACE")
    if namespace == "" {
        namespace = "default"
    }

    fmt.Printf("Monitor started. Watching namespace: %s\n", namespace)

    // Create a SharedInformerFactory
    // factory watches for changes and caches the results.
    // resyncPeriod: refresh the cache every 10 minutes 
    factory := informers.NewSharedInformerFactoryWithOptions(
        clientset,
        10*time.Minute,
        informers.WithNamespace(namespace), // Watch only specific namespace
    )

    // Get a Pod Informer
    podInformer := factory.Core().V1().Pods().Informer()

    // Register Event Handlers (The Event Loop)
    podInformer.AddEventHandler(cache.ResourceEventHandlerFuncs{
        AddFunc: func(obj interface{}) {
            pod := obj.(*corev1.Pod)
            fmt.Printf("EVENT: A new pod has been created -> %s\n", pod.Name)
        },
        UpdateFunc: func(oldObj, newObj interface{}) {
            pod := newObj.(*corev1.Pod)
            // UpdateFunc fires whenever ANY field changes (e.g., status, IP)
            fmt.Printf("EVENT: Pod has been updated -> %s (Status: %s)\n", pod.Name, pod.Status.Phase)
        },
        DeleteFunc: func(obj interface{}) {
            pod := obj.(*corev1.Pod)
            fmt.Printf("EVENT: Pod has been deleted -> %s\n", pod.Name)
        },
    })

    // Start the Factory (starts the underlying watchers)
    stopCh := make(chan struct{})
    defer close(stopCh)
    
    factory.Start(stopCh)

    // Wait for the initial cache sync (populate list before processing)
    if !cache.WaitForCacheSync(stopCh, podInformer.HasSynced) {
        panic("Timed out waiting for caches to sync")
    }

    fmt.Println("Monitor is listening for events...")
    
    // Block forever (or until stopCh is closed)
    select {}
}
