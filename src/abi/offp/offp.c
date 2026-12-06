#include <linux/module.h>
#include <linux/device.h>
#include <linux/genhd.h>
#include <linux/blkdev.h>
#include <linux/blk_types.h>
#include <linux/fs.h>
#include <scsi/scsi_device.h>
#include <scsi/scsi_host.h>

#define P(t, f)  printk(KERN_ERR "OFFP %s.%s=%zu\n", #t, #f, offsetof(struct t, f))
#define S(t)     printk(KERN_ERR "OFFP sizeof(%s)=%zu\n", #t, sizeof(struct t))

static int __init offp_init(void)
{
	printk(KERN_ERR "OFFP BEGIN\n");
	S(device);
	P(device, kobj); P(device, parent); P(device, p); P(device, type);
	P(device, bus); P(device, driver); P(device, mutex); P(device, links);
	P(device, power); P(device, pm_domain); P(device, archdata);
	P(device, of_node); P(device, fwnode); P(device, devt);
	P(device, class); P(device, groups); P(device, release);
	P(device, iommu_group); P(device, iommu);
	S(hd_struct);
	P(hd_struct, __dev); P(hd_struct, partno); P(hd_struct, nr_sects);
	S(gendisk);
	P(gendisk, major); P(gendisk, disk_name); P(gendisk, part_tbl);
	P(gendisk, part0); P(gendisk, fops); P(gendisk, queue);
	P(gendisk, private_data); P(gendisk, flags); P(gendisk, state);
	S(request_queue);
	P(request_queue, queue_flags); P(request_queue, limits);
	P(request_queue, nr_requests); P(request_queue, elevator);
	S(queue_limits);
	P(queue_limits, discard_alignment); P(queue_limits, discard_granularity);
	P(queue_limits, max_sectors); P(queue_limits, max_hw_sectors);
	S(block_device);
	P(block_device, bd_dev); P(block_device, bd_inode); P(block_device, bd_disk);
	S(scsi_device);
	P(scsi_device, sdev_gendev); P(scsi_device, sdev_dev); P(scsi_device, host);
	P(scsi_device, request_queue); P(scsi_device, sdev_state);
	S(Scsi_Host);
	P(Scsi_Host, shost_gendev); P(Scsi_Host, shost_dev); P(Scsi_Host, host_no);

	S(inode); S(super_block); S(dentry); S(file);

	printk(KERN_ERR "OFFP END\n");
	return -EINVAL;
}
module_init(offp_init);
MODULE_LICENSE("GPL");
