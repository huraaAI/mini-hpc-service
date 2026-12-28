Vagrant.configure("2") do |config|
  config.vm.box = "bento/fedora-latest"
  config.vm.box_version = "202511.16.0"
  config.vm.box_architecture = "arm64"
  config.vm.box_check_update = false
  config.vm.synced_folder ".", "/vagrant", disabled: true

  config.vm.provider "vmware_desktop" do |v|
    v.gui = false
    v.memory = 2048
    v.cpus = 2
  end
  config.vm.define "default", primary: true do |ctl|
    ctl.vm.hostname = "ctl"
    ctl.vm.network "private_network", ip: "192.168.56.10"
  end

  config.vm.define "cn1" do |cn1|
    cn1.vm.hostname = "cn1"
    cn1.vm.network "private_network", ip: "192.168.56.11"
  end
end
